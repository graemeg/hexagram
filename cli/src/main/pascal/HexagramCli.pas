{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ hexagram-cli: the headless driving adapter (docs/plan.adoc, "Hexagonal
  structure").  It wires the real adapters into the domain and prints
  results as JSON, for end-to-end tests and benchmarks.

    hexagram-cli project <project.xml | directory> [-p profile[,profile]]
                         [--pasbuild <path>] [--compiler <blaise>]
    hexagram-cli build <project.xml | directory> [goal]
      Runs a PasBuild goal (compile by default) and prints each problem as
      "<severity> <file>:<line>:<col>: <message>"; exit code 1 on failure.
    hexagram-cli check <project.xml | directory> <file>
      Checks a file as the editor does on save (blaise --check) and prints
      each problem as "<severity> <file>:<line>:<col>: <message>".
    hexagram-cli debug <project.xml | directory> --break <file>:<line> [--condition <expr>] [--watch <expr>] [--run-to <file>:<line>] [--config <name>]
      Builds the run configuration's module with the debug profile and runs
      it under the debug adapter ($HEXAGRAM_DEBUG_ADAPTER, else pdr-dap);
      at each stop prints the frames and variables, then resumes.

    hexagram-cli parse-check [--fuzz <n>] [--seed <s>] <directory>...
      Parses every .pas file under the directories with the language
      engine and checks that each tree gives back its file byte for byte;
      prints each file with error nodes (with the first one's position)
      and a summary.  Exit code 1 when a file does not round-trip.
      With --fuzz, each file is also mutated n times (a random token
      deleted, or a copy inserted: hx.lang.fuzz); every mutant must parse
      without an exception, round-trip, and take no more than twice the
      clean parse (plus 2 ms, for timer noise), and an incremental
      re-parse of it (hx.lang.incremental) must give the tree a full parse
      does.  Exit code 1 otherwise.

    hexagram-cli parse-bench <file>
      Times a full parse of the file (the quickest of ten), then a
      keystroke's re-parse: an 'x' typed before 200 identifiers chosen
      at random, each re-parsed incrementally from the clean tree; prints
      the median and the slowest, for the Phase 3 target of 16 ms.

    hexagram-cli vcs <directory> [file...]
      The Git state the IDE shows for a project in the directory: the
      branch (and its upstream), each changed file with its state, and
      each named file's changed lines against HEAD, as the gutter marks
      them ("M1+2": two modified lines from line 1, 0-based; "A" added;
      "D3-1": one line deleted before line 3).  git runs from PATH.
      Exit code 1 when the directory is in no Git working tree.

  Exit codes: 0 success, 1 the command failed, 2 usage error. }

program HexagramCli;

uses
  StrUtils, SysUtils, Generics.Collections, hx.core.paths, hx.core.process, hx.project.model, hx.project.buildtool,
  hx.project.pasbuild, hx.project.json, hx.project.files, hx.project.diagnostics, hx.project.runconfig,
  hx.core.dap, hx.core.breakpoints, hx.core.debugsession, hx.project.checker,
  hx.adapters.process, hx.adapters.toolchain, hx.adapters.files,
  IO.Files, async.fibers, hx.lang.syntax, hx.lang.tree, hx.lang.parser, hx.lang.fuzz, hx.lang.incremental, hx.lang.lexer, hx.lang.conditionals, hx.lang.resolve, hx.lang.completion, hx.lang.queries, hx.lang.outline, hx.index.code, hx.index.store, hx.index.usages, hx.index.rename,
  hx.core.search, hx.core.text, hx.core.version, hx.core.files, hx.vcs.status, hx.vcs.changes, hx.vcs.git, hx.vcs.log, hx.vcs.blame, hx.vcs.graph;

type
  TCliDebugView = class(IDebugView)
  public
    procedure StateChanged();
    procedure Output(const AText: string; AError: Boolean);
    procedure Evaluated(const AExpression, AResult: string; AOk: Boolean);
  end;

procedure TCliDebugView.StateChanged();
begin
end;

procedure TCliDebugView.Output(const AText: string; AError: Boolean);
begin
  Write('| ', AText);
end;

procedure TCliDebugView.Evaluated(const AExpression, AResult: string; AOk: Boolean);
begin
  WriteLn('  ', AExpression, ' = ', AResult);
end;

procedure Usage();
begin
  WriteLn(StdErr, 'usage: hexagram-cli project <project.xml | directory> [-p profile[,profile]] [--pasbuild <path>] [--compiler <blaise>]');
  WriteLn(StdErr, '       hexagram-cli build <project.xml | directory> [goal]');
  WriteLn(StdErr, '       hexagram-cli check <project.xml | directory> <file>');
  WriteLn(StdErr, '       hexagram-cli debug <project.xml | directory> --break <file>:<line> [--condition <expr>] [--watch <expr>] [--run-to <file>:<line>] [--config <name>]');
  WriteLn(StdErr, '       hexagram-cli parse-check [--fuzz <n>] [--seed <s>] <directory>...');
  WriteLn(StdErr, '       hexagram-cli parse-bench <file>');
  WriteLn(StdErr, '       hexagram-cli resolve-check [--compiler <blaise>] [--unit-path <dir>]... [--show <n>] <file | directory>...');
  WriteLn(StdErr, '       hexagram-cli token-check [--compiler <blaise>] [--show <n>] <file | directory>...');
  WriteLn(StdErr, '       hexagram-cli index [--find <pattern>] [--cache <dir>] <directory>...');
  WriteLn(StdErr, '       hexagram-cli bench [--compiler <blaise>] [--copies <n>] <directory>...');
  WriteLn(StdErr, '       hexagram-cli rename-check <project directory> [--count <n>] [--batch <n>] [--seed <n>] [--goal <goal>]');
  WriteLn(StdErr, '       hexagram-cli vcs <directory> [file...]');
  WriteLn(StdErr, '       hexagram-cli blame <file>');
  WriteLn(StdErr, '       hexagram-cli log <directory> [-n <count>] [--files]');
  WriteLn(StdErr, '       hexagram-cli commit <directory> -m <message> [--amend] [--part <file> <text-file>]... [file...]');
  WriteLn(StdErr, '       hexagram-cli rollback <directory> <file>...');
  WriteLn(StdErr, '       hexagram-cli fetch|pull <directory>');
  WriteLn(StdErr, '       hexagram-cli push <directory> [--force]');
  WriteLn(StdErr, '       hexagram-cli branches <directory>');
  WriteLn(StdErr, '       hexagram-cli --version');
end;

{ The project file for AArg: a project.xml, or a directory holding one. }
function ProjectFileOf(const AArg: string): string;
begin
  Result := AArg;
  if not IsAbsolutePath(Result) then
    Result := JoinPath(GetCurrentDir(), Result);
  Result := NormalisePath(Result);
  if DirectoryExists(Result) then
    Result := JoinPath(Result, 'project.xml');
end;

function SplitProfiles(const AText: string): TArgs;
var
  I, Start, N: Int;
begin
  SetLength(Result, 0);
  N := 0;
  Start := 0;
  for I := 0 to Length(AText) do
    if (I = Length(AText)) or (AText[I] = 44) then  // comma
    begin
      if I > Start then
      begin
        SetLength(Result, N + 1);
        Result[N] := Copy(AText, Start, I - Start);
        N := N + 1;
      end;
      Start := I + 1;
    end;
end;

function RunProject(): Int;
var
  I: Int;
  FileArg, PasBuild, Compiler: string;
  Profiles: TArgs;
  Tool: IBuildTool;
  P: TProject;
begin
  FileArg := '';
  PasBuild := DefaultPasBuild();
  Compiler := DefaultBlaiseCompiler();
  SetLength(Profiles, 0);
  I := 2;
  while I <= ParamCount() do
  begin
    if (ParamStr(I) = '-p') and (I < ParamCount()) then
    begin
      Profiles := SplitProfiles(ParamStr(I + 1));
      I := I + 2;
    end
    else if (ParamStr(I) = '--pasbuild') and (I < ParamCount()) then
    begin
      PasBuild := ParamStr(I + 1);
      I := I + 2;
    end
    else if (ParamStr(I) = '--compiler') and (I < ParamCount()) then
    begin
      Compiler := ParamStr(I + 1);
      I := I + 2;
    end
    else if FileArg = '' then
    begin
      FileArg := ParamStr(I);
      I := I + 1;
    end
    else
    begin
      Usage();
      Exit(2);
    end;
  end;
  if FileArg = '' then
  begin
    Usage();
    Exit(2);
  end;
  FileArg := ProjectFileOf(FileArg);
  if not FileExists(FileArg) then
  begin
    WriteLn(StdErr, 'hexagram-cli: no project file: ', FileArg);
    Exit(1);
  end;
  Tool := TPasBuildTool.Create(TLocalProcessRunner.Create(), PasBuild, Compiler);
  try
    P := Tool.Resolve(FileArg, Profiles);
  except
    on E: EBuildToolError do
    begin
      WriteLn(StdErr, 'hexagram-cli: ', E.Message);
      Exit(1);
    end;
  end;
  WriteLn(ProjectToJson(P));
  Result := 0;
end;

function RunBuild(): Int;
var
  F, Goal: string;
  Tool: IBuildTool;
  P: TProject;
  R: TProcessResult;
  D: TList<TDiagnostic>;
  I: Int;
  Sev: string;
begin
  if ParamCount() < 2 then
  begin
    Usage();
    Exit(2);
  end;
  F := ProjectFileOf(ParamStr(2));
  Goal := 'compile';
  if ParamCount() >= 3 then
    Goal := ParamStr(3);
  Tool := TPasBuildTool.Create(TLocalProcessRunner.Create(), DefaultPasBuild(), DefaultBlaiseCompiler());
  try
    P := Tool.Resolve(F, Args([]));
    R := Tool.RunGoal(F, Goal, '', Args([]));
  except
    on E: EBuildToolError do
    begin
      WriteLn(StdErr, 'hexagram-cli: ', E.Message);
      Exit(1);
    end;
  end;
  D := ParseDiagnostics(AllOutput(R), P, CollectProjectFiles(P, TLocalFileSystem.Create()));
  for I := 0 to D.Count - 1 do
  begin
    if D[I].Severity = dsError then Sev := 'error' else Sev := 'warning';
    if D[I].Path <> '' then
      WriteLn(Sev, ' ', D[I].Path, ':', D[I].Line + 1, ':', D[I].Col + 1, ': ', D[I].Message)
    else
      WriteLn(Sev, ' ', D[I].Unit_, ':', D[I].Line + 1, ':', D[I].Col + 1, ': ', D[I].Message);
  end;
  if R.ExitCode = 0 then
    WriteLn(Goal, ' succeeded')
  else
    WriteLn(Goal, ' failed');
  Result := Ord(R.ExitCode <> 0);
end;

{ APath as given when it exists, else the project file it names. }
function ResolveBreakFile(const APath: string; AFiles: TList<TProjectFile>): string;
var
  I: Int;
begin
  if FileExists(APath) then
    Exit(NormalisePath(JoinPath(GetCurrentDir(), APath)));
  for I := 0 to AFiles.Count - 1 do
    if (AFiles[I].RelativePath = APath) or (BaseName(AFiles[I].Path) = APath) then
      Exit(AFiles[I].Path);
  Result := '';
end;

procedure PrintStop(S: TDebugSession);
var
  I: Int;
begin
  WriteLn('stopped (', S.StopReason, ')', ' ', S.StopText);
  { The selected frame (the one the variables are from) is marked. }
  for I := 0 to S.Frames.Count - 1 do
  begin
    if I = S.SelectedFrame then
      Write('> #')
    else
      Write('  #');
    if S.Frames[I].Path <> '' then
      WriteLn(I, ' ', S.Frames[I].Name, ' at ', BaseName(S.Frames[I].Path), ':', S.Frames[I].Line + 1)
    else
      WriteLn(I, ' ', S.Frames[I].Name);
  end;
  for I := 0 to S.Variables.Count - 1 do
    WriteLn('  ', S.Variables[I].Scope, ' ', S.Variables[I].Name, ' = ', S.Variables[I].Value);
  for I := 0 to S.WatchCount() - 1 do
    if S.Watch(I).Ok then
      WriteLn('  watch ', S.Watch(I).Expression, ' = ', S.Watch(I).Value)
    else
      WriteLn('  watch ', S.Watch(I).Expression, ': ', S.Watch(I).Value);
end;

{ File:Line to a project path and a 0-based line; False when not found. }
function ParseLocation(const ASpec: string; AFiles: TList<TProjectFile>; out APath: string;
  out ALine: Int): Boolean;
var
  I, Colon: Int;
begin
  Colon := -1;
  for I := Length(ASpec) - 1 downto 0 do
    if ASpec[I] = 58 then  // ':'
    begin
      Colon := I;
      Break;
    end;
  APath := '';
  if Colon > 0 then
    APath := ResolveBreakFile(Copy(ASpec, 0, Colon), AFiles);
  ALine := StrToIntDef(Copy(ASpec, Colon + 1, Length(ASpec) - Colon - 1), 1) - 1;
  Result := APath <> '';
end;

function RunCheck(): Int;
var
  F, Path, Sev: string;
  Tool: IBuildTool;
  P: TProject;
  Files: TList<TProjectFile>;
  D: TList<TDiagnostic>;
  I: Int;
begin
  if ParamCount() < 3 then
  begin
    Usage();
    Exit(2);
  end;
  F := ProjectFileOf(ParamStr(2));
  Tool := TPasBuildTool.Create(TLocalProcessRunner.Create(), DefaultPasBuild(), DefaultBlaiseCompiler());
  try
    P := Tool.Resolve(F, Args([]));
  except
    on X: EBuildToolError do
    begin
      WriteLn(StdErr, 'hexagram-cli: ', X.Message);
      Exit(1);
    end;
  end;
  Files := CollectProjectFiles(P, TLocalFileSystem.Create());
  Path := ResolveBreakFile(ParamStr(3), Files);
  if Path = '' then
  begin
    WriteLn(StdErr, 'hexagram-cli: no such source: ', ParamStr(3));
    Exit(2);
  end;
  D := TBlaiseChecker.Create(TLocalProcessRunner.Create(), DefaultBlaiseCompiler(), TLocalFileSystem.Create())
    .Check(P, Files, Path);
  for I := 0 to D.Count - 1 do
  begin
    if D[I].Severity = dsError then Sev := 'error' else Sev := 'warning';
    WriteLn(Sev, ' ', D[I].Path, ':', D[I].Line + 1, ':', D[I].Col + 1, ': ', D[I].Message);
  end;
  if D.Count = 0 then
    WriteLn('no problems');
  Result := 0;
end;

function RunDebug(): Int;
var
  F, ConfigName, Problems, Path, LastPath, RunToPath, O, E, Body: string;
  I, Line, LastLine, RunToLine: Int;
  Watches: TList<string>;
  Tool: IBuildTool;
  P: TProject;
  Configs: TRunConfigs;
  C: TRunConfig;
  Files: TList<TProjectFile>;
  Bps: TBreakpoints;
  R: TProcessResult;
  PSpec: TProcessSpec;
  Adapter: IRunningProcess;
  L: TDebugLaunch;
  Session: TDebugSession;
  Decoder: TDapDecoder;
  Shown: Boolean;
begin
  if ParamCount() < 2 then
  begin
    Usage();
    Exit(2);
  end;
  F := ProjectFileOf(ParamStr(2));
  ConfigName := '';
  Tool := TPasBuildTool.Create(TLocalProcessRunner.Create(), DefaultPasBuild(), DefaultBlaiseCompiler());
  try
    P := Tool.Resolve(F, Args([]));
  except
    on X: EBuildToolError do
    begin
      WriteLn(StdErr, 'hexagram-cli: ', X.Message);
      Exit(1);
    end;
  end;
  Files := CollectProjectFiles(P, TLocalFileSystem.Create());
  Bps := TBreakpoints.Create();
  Watches := TList<string>.Create();
  LastPath := '';
  RunToPath := '';
  I := 3;
  while I <= ParamCount() do
  begin
    if (ParamStr(I) = '--break') and (I < ParamCount()) then
    begin
      if not ParseLocation(ParamStr(I + 1), Files, Path, Line) then
      begin
        WriteLn(StdErr, 'hexagram-cli: no such source: ', ParamStr(I + 1));
        Exit(2);
      end;
      Bps.Toggle(Path, Line);
      LastPath := Path;
      LastLine := Line;
      I := I + 2;
    end
    else if (ParamStr(I) = '--condition') and (I < ParamCount()) and (LastPath <> '') then
    begin
      Bps.SetCondition(LastPath, LastLine, ParamStr(I + 1));
      I := I + 2;
    end
    else if (ParamStr(I) = '--watch') and (I < ParamCount()) then
    begin
      Watches.Add(ParamStr(I + 1));
      I := I + 2;
    end
    else if (ParamStr(I) = '--run-to') and (I < ParamCount()) then
    begin
      if not ParseLocation(ParamStr(I + 1), Files, RunToPath, RunToLine) then
      begin
        WriteLn(StdErr, 'hexagram-cli: no such source: ', ParamStr(I + 1));
        Exit(2);
      end;
      I := I + 2;
    end
    else if (ParamStr(I) = '--config') and (I < ParamCount()) then
    begin
      ConfigName := ParamStr(I + 1);
      I := I + 2;
    end
    else
    begin
      Usage();
      Exit(2);
    end;
  end;
  Configs := LoadRunConfigs(TLocalFileSystem.Create(), P, Problems);
  if Problems <> '' then
    WriteLn(StdErr, Problems);
  C := nil;
  if ConfigName <> '' then
    C := FindRunConfig(Configs, ConfigName)
  else if Configs.Count > 0 then
    C := Configs[0];
  if C = nil then
  begin
    WriteLn(StdErr, 'hexagram-cli: no run configuration to debug');
    Exit(1);
  end;
  R := Tool.RunGoal(F, 'compile', C.Module, Args(['debug']));
  if R.ExitCode <> 0 then
  begin
    WriteLn(AllOutput(R));
    WriteLn('build failed');
    Exit(1);
  end;
  PSpec.Executable := DefaultDebugAdapter();
  PSpec.Args := Args([]);
  PSpec.WorkingDirectory := C.WorkingDirectory;
  try
    Adapter := TLocalProcessLauncher.Create().Launch(PSpec);
  except
    on X: EProcessError do
    begin
      WriteLn(StdErr, 'hexagram-cli: ', X.Message);
      Exit(1);
    end;
  end;
  L.Program_ := C.Executable;
  L.Args := C.Args;
  L.WorkingDirectory := C.WorkingDirectory;
  L.StopOnEntry := False;
  Session := TDebugSession.Create(
    procedure (const ABody: string)
    begin
      Adapter.Write(DapEncode(ABody));
    end, TCliDebugView.Create(), Bps, L);
  for I := 0 to Watches.Count - 1 do
    Session.AddWatch(Watches[I]);
  Decoder := TDapDecoder.Create();
  Session.Start();
  Shown := False;
  while Adapter.Read(200, O, E) do
  begin
    if E <> '' then
      Write('| ', E);
    Decoder.Feed(O);
    while Decoder.Next(Body) do
      Session.Receive(Body);
    if (Session.State = dbsPaused) and not Session.Waiting() and not Shown then
    begin
      PrintStop(Session);
      Shown := True;
      if RunToPath <> '' then
      begin
        WriteLn('run to ', BaseName(RunToPath), ':', RunToLine + 1);
        Session.RunToCursor(RunToPath, RunToLine);
        RunToPath := '';
      end
      else
        Session.Resume();
    end
    else if Session.State <> dbsPaused then
      Shown := False;
    if Session.State = dbsEnded then
      Adapter.CloseInput();
  end;
  Adapter.WaitForExit();
  WriteLn('exited with code ', Session.ExitCode);
  Result := 0;
end;

{ The first error node's offset, or -1. }
function FirstError(AGreen: TGreen; AOffset: Int): Int;
var
  I, At, R: Int;
begin
  if AGreen.IsToken() then
    Exit(-1);
  if AGreen.Kind = skError then
    Exit(AOffset);
  At := AOffset;
  for I := 0 to AGreen.Children.Count - 1 do
  begin
    R := FirstError(AGreen.Children[I], At);
    if R >= 0 then
      Exit(R);
    At := At + AGreen.Children[I].Width;
  end;
  Result := -1;
end;

function LineColOf(const AText: string; AOffset: Int): string;
var
  I, Line, Col: Int;
begin
  Line := 1;
  Col := 1;
  for I := 0 to AOffset - 1 do
    if AText[I] = 10 then
    begin
      Line := Line + 1;
      Col := 1;
    end
    else
      Col := Col + 1;
  Result := IntToStr(Line) + ':' + IntToStr(Col);
end;

{ The quickest of three parses, in nanoseconds. }
function CleanParseNs(const AText: string): Int64;
var
  I: Int;
  T0, T: Int64;
begin
  Result := High(Int64);
  for I := 1 to 3 do
  begin
    T0 := MonotonicNowNs();
    Parse(AText);
    T := MonotonicNowNs() - T0;
    if T < Result then
      Result := T;
  end;
end;

function RunParseCheck(): Int;
const
  SlackNs = 2000000;
var
  I, J, K, Files, Bytes, WithErrors, Broken, At, Fuzz, Mutants, Crashed, Slow, First: Int;
  Paths, Dirs: TList<string>;
  Fs: TLocalFileSystem;
  Text: string;
  G: TGreen;
  Seed: UInt32;
  M: TMutation;
  Clean, T0, T: Int64;
  Worst: Float64;
  Ok: Boolean;
  Old: TGreen;
  R: TReparse;
  Reparsed, Incremental: Int;
begin
  Fuzz := 0;
  Seed := 1;
  Dirs := TList<string>.Create();
  I := 2;
  while I <= ParamCount() do
  begin
    if (ParamStr(I) = '--fuzz') and (I < ParamCount()) then
    begin
      Fuzz := StrToIntDef(ParamStr(I + 1), 0);
      I := I + 1;
    end
    else if (ParamStr(I) = '--seed') and (I < ParamCount()) then
    begin
      Seed := UInt32(StrToIntDef(ParamStr(I + 1), 1));
      I := I + 1;
    end
    else
      Dirs.Add(ParamStr(I));
    I := I + 1;
  end;
  if Dirs.Count = 0 then
  begin
    Usage();
    Exit(2);
  end;
  Fs := TLocalFileSystem.Create();
  Files := 0;
  Bytes := 0;
  WithErrors := 0;
  Broken := 0;
  Mutants := 0;
  Crashed := 0;
  Slow := 0;
  Worst := 0;
  Reparsed := 0;
  Incremental := 0;
  for I := 0 to Dirs.Count - 1 do
  begin
    Paths := FindFiles(Dirs[I], '*.pas');
    for J := 0 to Paths.Count - 1 do
    begin
      Text := Fs.ReadText(Paths[J]);
      G := Parse(Text);
      Files := Files + 1;
      Bytes := Bytes + Length(Text);
      if GreenText(G) <> Text then
      begin
        WriteLn('NO ROUND TRIP ', Paths[J]);
        Broken := Broken + 1;
      end;
      At := FirstError(G, 0);
      if At >= 0 then
      begin
        WriteLn('errors ', ErrorCount(G), ' ', Paths[J], ':', LineColOf(Text, At));
        WithErrors := WithErrors + 1;
      end;
      if Fuzz > 0 then
      begin
        Clean := CleanParseNs(Text);
        Old := G;
        for K := 1 to Fuzz do
        begin
          First := Int(Seed);
          M := Mutate(Text, Seed);
          if M.Kind = mkNone then
            Break;
          Mutants := Mutants + 1;
          Ok := True;
          T0 := MonotonicNowNs();
          try
            G := Parse(M.Text);
          except
            on E: Exception do
            begin
              WriteLn('CRASH ', Paths[J], ' (seed ', First, ', ', M.Description, '): ', E.Message);
              Crashed := Crashed + 1;
              Ok := False;
            end;
          end;
          T := MonotonicNowNs() - T0;
          if not Ok then
            Continue;
          if GreenText(G) <> M.Text then
          begin
            WriteLn('NO ROUND TRIP ', Paths[J], ' (seed ', First, ', ', M.Description, ')');
            Broken := Broken + 1;
          end;
          if Clean > 0 then
            if T / Clean > Worst then
              Worst := T / Clean;
          R := Reparse(Old, M.Text, M.Start, M.Removed, M.Inserted);
          Reparsed := Reparsed + 1;
          if R.Incremental then
            Incremental := Incremental + 1;
          if not SameGreen(R.Tree, G) then
          begin
            WriteLn('REPARSE DIFFERS ', Paths[J], ' (seed ', First, ', ', M.Description, ')');
            Broken := Broken + 1;
          end;
          if T > 2 * Clean + SlackNs then
          begin
            WriteLn('SLOW ', Paths[J], ' (seed ', First, ', ', M.Description, '): ',
              T div 1000, ' us against ', Clean div 1000, ' us clean');
            Slow := Slow + 1;
          end;
        end;
      end;
    end;
  end;
  WriteLn(Files, ' files, ', Bytes, ' bytes; ', WithErrors,
    ' with errors, ', Broken, ' not round-tripped');
  if Fuzz > 0 then
    WriteLn(Mutants, ' mutants; ', Crashed, ' crashed, ', Slow, ' slow; worst ',
      Format('%.2f', [Worst]), 'x the clean parse; ', Reparsed, ' re-parsed, ', Incremental,
      ' of them incrementally, all as a full parse');
  if (Broken > 0) or (Crashed > 0) or (Slow > 0) then
    Result := 1
  else
    Result := 0;
end;

{ index: a cold index of the directories' .pas files (the code graph's
  first measure, docs/plan.adoc "Performance targets"), and with --find
  the symbols a pattern matches, with the time the query took. }
function RunIndex(): Int;
var
  I, J, Lines: Int;
  Find, Text, Cache: string;
  Stores: TIndexStores;
  Stats: TIndexStats;
  Inputs, Files: TList<string>;
  Fs: TLocalFileSystem;
  X: TCodeIndex;
  T0, T: Int64;
  Found: TCodeSymbols;
  S: TCodeSymbol;
begin
  Find := '';
  Cache := '';
  Inputs := TList<string>.Create();
  I := 2;
  while I <= ParamCount() do
  begin
    if (ParamStr(I) = '--find') and (I < ParamCount()) then
    begin
      Find := ParamStr(I + 1);
      I := I + 1;
    end
    else if (ParamStr(I) = '--cache') and (I < ParamCount()) then
    begin
      Cache := ExpandFileName(ParamStr(I + 1));
      I := I + 1;
    end
    else
      Inputs.Add(ExpandFileName(ParamStr(I)));
    I := I + 1;
  end;
  if Inputs.Count = 0 then
  begin
    Usage();
    Exit(2);
  end;
  Fs := TLocalFileSystem.Create();
  Files := TList<string>.Create();
  for I := 0 to Inputs.Count - 1 do
    for Text in FindFiles(Inputs[I], '*.pas') do
      Files.Add(Text);
  X := TCodeIndex.Create();
  Lines := 0;
  T0 := MonotonicNowNs();
  if Cache <> '' then
  begin
    { Through the persisted stores (hx.index.store), as the IDE starts. }
    Stores := TIndexStores.Create(Fs, '', Cache);
    Stats := IndexFiles(X, Files, Fs, Stores);
    Stores.SaveAll();
    T := MonotonicNowNs() - T0;
    WriteLn(X.FileCount(), ' files (', Stats.Parsed, ' parsed, ', Stats.Reused, ' from the cache, ',
      Stats.Failed, ' unreadable), ', X.SymbolCount(), ' symbols, indexed and saved in ',
      Format('%.2f', [T / 1000000000.0]), ' s');
  end
  else
  begin
    for I := 0 to Files.Count - 1 do
    begin
      Text := Fs.ReadText(Files[I]);
      for J := 0 to Length(Text) - 1 do
        if Text[J] = 10 then
          Lines := Lines + 1;
      X.Update(Files[I], Text);
    end;
    T := MonotonicNowNs() - T0;
    WriteLn(X.FileCount(), ' files, ', Lines, ' lines, ', X.SymbolCount(), ' symbols, indexed in ',
      Format('%.2f', [T / 1000000000.0]), ' s');
  end;
  if Find <> '' then
  begin
    T0 := MonotonicNowNs();
    Found := X.FindSymbols(Find, False, 20);
    T := MonotonicNowNs() - T0;
    for S in Found do
      if S.Container <> '' then
        WriteLn('  ', S.Container, '.', S.Name, S.Detail, '  ', S.UnitName)
      else
        WriteLn('  ', S.Name, S.Detail, '  ', S.UnitName);
    WriteLn('found in ', Format('%.1f', [T / 1000000.0]), ' ms');
  end;
  Result := 0;
end;


{ token-check: Hexagram's lexer (conditionals applied) against the
  compiler's (`blaise --emit-tokens`), token by token at the same line and
  column: the same class (identifier, number, string, asm block, or the
  keyword or symbol itself).  Exit 0 when every token agrees. }
function RunTokenCheck(): Int;
var
  I, J, K, Show, Shown, Compared, Agreed, Failed, OnlyCompiler, OnlyHexagram, Line, Col, AsmEnd: Int;
  Compiler, Path, Text, TokPath, Key, Want, Got: string;
  Inputs, Files, Fields, Lines: TList<string>;
  Theirs: TDictionary<string, string>;
  Matched, Directives: TDictionary<string, Boolean>;
  Mine: TList<TLexToken>;
  Starts: TList<Int>;
  Fs: TLocalFileSystem;
  Runner: TLocalProcessRunner;
  Args: TArgs;
  R: TProcessResult;
  T: TLexToken;

  function SplitTabs(const S: string): TList<string>;
  var
    P, Q: Int;
  begin
    Result := TList<string>.Create();
    P := 0;
    for Q := 0 to Length(S) do
      if (Q = Length(S)) or (S[Q] = 9) then
      begin
        Result.Add(Copy(S, P, Q - P));
        P := Q + 1;
      end;
  end;

  function TheirClass(const AKind: string): string;
  begin
    if AKind = 'identifier' then
      Result := 'identifier'
    else if (AKind = 'integer literal') or (AKind = 'float literal') then
      Result := 'number'
    else if AKind = 'string literal' then
      Result := 'string'
    else
      Result := LowerCase(AKind);
  end;

  function MyClass(const AToken: TLexToken): string;
  begin
    case AToken.Kind of
      skIdent: Result := 'identifier';
      skNumber: Result := 'number';
      skString, skTextBlock: Result := 'string';
    else
      Result := LowerCase(Copy(Text, AToken.Start, AToken.Len));
    end;
  end;

begin
  Compiler := DefaultBlaiseCompiler();
  Show := 30;
  Inputs := TList<string>.Create();
  I := 2;
  while I <= ParamCount() do
  begin
    if (ParamStr(I) = '--compiler') and (I < ParamCount()) then
    begin
      Compiler := ParamStr(I + 1);
      I := I + 1;
    end
    else if (ParamStr(I) = '--show') and (I < ParamCount()) then
    begin
      Show := StrToIntDef(ParamStr(I + 1), 30);
      I := I + 1;
    end
    else
      Inputs.Add(ParamStr(I));
    I := I + 1;
  end;
  if Inputs.Count = 0 then
  begin
    Usage();
    Exit(2);
  end;
  Fs := TLocalFileSystem.Create();
  Files := TList<string>.Create();
  for I := 0 to Inputs.Count - 1 do
    if EndsStr('.pas', LowerCase(Inputs[I])) then
      Files.Add(ExpandFileName(Inputs[I]))
    else
    begin
      Lines := FindFiles(ExpandFileName(Inputs[I]), '*.pas');
      for J := 0 to Lines.Count - 1 do
        Files.Add(Lines[J]);
    end;
  Runner := TLocalProcessRunner.Create();
  TokPath := GetTempDir() + 'hexagram-token-check.tokens';
  Compared := 0;
  Agreed := 0;
  Failed := 0;
  OnlyCompiler := 0;
  OnlyHexagram := 0;
  Shown := 0;
  for I := 0 to Files.Count - 1 do
  begin
    Path := Files[I];
    { --emit-tokens on its own only lexes. }
    SetLength(Args, 4);
    Args[0] := '--emit-tokens';
    Args[1] := TokPath;
    Args[2] := '--source';
    Args[3] := Path;
    if Fs.Exists(TokPath) then
      DeleteFile(TokPath);
    R := Runner.Run(Compiler, Args);
    if not Fs.Exists(TokPath) then
    begin
      WriteLn('not lexed: ', Path);
      Failed := Failed + 1;
      Continue;
    end;
    Text := Fs.ReadText(Path);
    Starts := TList<Int>.Create();
    Starts.Add(0);
    for J := 0 to Length(Text) - 1 do
      if Text[J] = 10 then
        Starts.Add(J + 1);
    Theirs := TDictionary<string, string>.Create();
    Matched := TDictionary<string, Boolean>.Create();
    Directives := TDictionary<string, Boolean>.Create();
    Lines := SplitLines(Fs.ReadText(TokPath));
    for J := 0 to Lines.Count - 1 do
    begin
      Fields := SplitTabs(Lines[J]);
      if Fields.Count >= 3 then
        Theirs[Fields[0] + ':' + Fields[1]] := TheirClass(Fields[2]);
    end;
    Mine := Lex(Text);
    ApplyConditionals(Mine, Text, DefaultDefines());
    AsmEnd := -1;
    Line := 0;
    for J := 0 to Mine.Count - 1 do
    begin
      T := Mine[J];
      if T.Start < AsmEnd then
        Continue;
      { Tokens come in order: the line only moves on. }
      while (Line + 1 < Starts.Count) and (Starts[Line + 1] <= T.Start) do
        Line := Line + 1;
      Col := T.Start - Starts[Line] + 1;
      Key := IntToStr(Line + 1) + ':' + IntToStr(Col);
      { The tokens an EMBED stands for sit at its directive. }
      if T.Kind = skDirective then
        Directives[Key] := True;
      if IsTrivia(T.Kind) then
        Continue;
      Compared := Compared + 1;
      Got := MyClass(T);
      if not Theirs.TryGetValue(Key, Want) then
      begin
        OnlyHexagram := OnlyHexagram + 1;
        Want := '(none)';
      end
      else
      begin
        Matched[Key] := True;
        { The compiler takes an asm block whole: skip ours up to its end. }
        if Want = 'asm block' then
        begin
          K := J + 1;
          while (K < Mine.Count) and not ((Mine[K].Kind = skKwEnd)) do
            K := K + 1;
          if K < Mine.Count then
            AsmEnd := Mine[K].Start + Mine[K].Len;
          if Got = 'asm' then
            Got := 'asm block';
        end;
      end;
      if Got = Want then
        Agreed := Agreed + 1
      else if Shown < Show then
      begin
        WriteLn(Path, ':', Line + 1, ':', Col, ' ', Copy(Text, T.Start, T.Len), ': compiler ', Want,
          '; hexagram ', Got);
        Shown := Shown + 1;
      end;
    end;
    for Key in Theirs.Keys() do
    begin
      if Matched.ContainsKey(Key) or Directives.ContainsKey(Key) then
        Continue;
      OnlyCompiler := OnlyCompiler + 1;
      if Shown < Show then
      begin
        WriteLn(Path, ':', Key, ' compiler ', Theirs[Key], '; hexagram (none)');
        Shown := Shown + 1;
      end;
    end;
  end;
  if Fs.Exists(TokPath) then
    DeleteFile(TokPath);
  WriteLn(Files.Count, ' files (', Failed, ' not lexed), ', Compared, ' tokens compared');
  if Compared > 0 then
    WriteLn('agreed ', Agreed, ' (', Format('%.2f', [100.0 * Agreed / Compared]), '%), only the compiler''s ', OnlyCompiler,
      ', only Hexagram''s ', OnlyHexagram);
  if (Agreed = Compared) and (OnlyCompiler = 0) and (Failed = 0) then
    Result := 0
  else
    Result := 1;
end;


{ The resolver against the compiler (docs/plan.adoc, "Language engine",
  parity test 3): each file is compiled with --check --emit-xref, and every
  name the compiler resolved is resolved by Hexagram too; the declarations
  must be the same (kind, unit, qualified name).  Builtins (no unit) have
  no source and are left out. }
function RunResolveCheck(): Int;
var
  I, J, K, Show, Shown, Compared, Agreed, Unresolved, Builtins, Failed, Line, Col, Off: Int;
  Compiler, Path, Text, XrefPath, Want, Got: string;
  Inputs, UnitDirs, Files, Fields, Lines: TList<string>;
  Fs: TLocalFileSystem;
  Runner: TLocalProcessRunner;
  Args: TArgs;
  R: TProcessResult;
  Finder: TDeclFinder;
  T: TDeclTarget;
  Id: TDeclIdentity;
  Starts: TList<Int>;

  function SplitTabs(const S: string): TList<string>;
  var
    P, Q: Int;
  begin
    Result := TList<string>.Create();
    P := 0;
    for Q := 0 to Length(S) do
      if (Q = Length(S)) or (S[Q] = 9) then
      begin
        Result.Add(Copy(S, P, Q - P));
        P := Q + 1;
      end;
  end;

begin
  Compiler := DefaultBlaiseCompiler();
  Show := 30;
  Inputs := TList<string>.Create();
  UnitDirs := TList<string>.Create();
  I := 2;
  while I <= ParamCount() do
  begin
    if (ParamStr(I) = '--compiler') and (I < ParamCount()) then
    begin
      Compiler := ParamStr(I + 1);
      I := I + 1;
    end
    else if (ParamStr(I) = '--unit-path') and (I < ParamCount()) then
    begin
      UnitDirs.Add(ExpandFileName(ParamStr(I + 1)));
      I := I + 1;
    end
    else if (ParamStr(I) = '--show') and (I < ParamCount()) then
    begin
      Show := StrToIntDef(ParamStr(I + 1), 30);
      I := I + 1;
    end
    else
      Inputs.Add(ParamStr(I));
    I := I + 1;
  end;
  if Inputs.Count = 0 then
  begin
    Usage();
    Exit(2);
  end;
  Fs := TLocalFileSystem.Create();
  Files := TList<string>.Create();
  for I := 0 to Inputs.Count - 1 do
    if EndsStr('.pas', LowerCase(Inputs[I])) then
    begin
      Files.Add(ExpandFileName(Inputs[I]));
      UnitDirs.Add(ExtractFileDir(ExpandFileName(Inputs[I])));
    end
    else
    begin
      UnitDirs.Add(ExpandFileName(Inputs[I]));
      Lines := FindFiles(ExpandFileName(Inputs[I]), '*.pas');
      for J := 0 to Lines.Count - 1 do
        Files.Add(Lines[J]);
    end;
  { Then the compiler's own units (stdlib, RTL), as the IDE looks them up. }
  Lines := CompilerUnitPaths(TLocalProcessRunner.Create(), Compiler);
  for J := 0 to Lines.Count - 1 do
    if UnitDirs.IndexOf(Lines[J]) < 0 then
      UnitDirs.Add(Lines[J]);
  Finder := TDeclFinder.Create(
    function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    var
      D: string;
    begin
      for D in UnitDirs do
      begin
        APath := D + '/' + AUnit + '.pas';
        if not Fs.Exists(APath) then
          APath := D + '/' + LowerCase(AUnit) + '.pas';
        if Fs.Exists(APath) then
        begin
          AText := Fs.ReadText(APath);
          Exit(True);
        end;
      end;
      Result := False;
    end);
  Runner := TLocalProcessRunner.Create();
  XrefPath := GetTempDir() + 'hexagram-resolve-check.xref';
  Compared := 0;
  Agreed := 0;
  Unresolved := 0;
  Builtins := 0;
  Failed := 0;
  Shown := 0;
  for I := 0 to Files.Count - 1 do
  begin
    Path := Files[I];
    SetLength(Args, 6 + 2 * UnitDirs.Count);
    Args[0] := '--check';
    Args[1] := '--emit-xref';
    Args[2] := XrefPath;
    Args[3] := '--source';
    Args[4] := Path;
    Args[5] := '--diagnostics=text';
    for J := 0 to UnitDirs.Count - 1 do
    begin
      Args[6 + 2 * J] := '--unit-path';
      Args[7 + 2 * J] := UnitDirs[J];
    end;
    if Fs.Exists(XrefPath) then
      DeleteFile(XrefPath);
    R := Runner.Run(Compiler, Args);
    if (R.ExitCode <> 0) or not Fs.Exists(XrefPath) then
    begin
      WriteLn('not compiled: ', Path);
      Failed := Failed + 1;
      Continue;
    end;
    Text := Fs.ReadText(Path);
    Starts := TList<Int>.Create();
    Starts.Add(0);
    for J := 0 to Length(Text) - 1 do
      if Text[J] = 10 then
        Starts.Add(J + 1);
    Lines := SplitLines(Fs.ReadText(XrefPath));
    for J := 0 to Lines.Count - 1 do
    begin
      Fields := SplitTabs(Lines[J]);
      if (Fields.Count < 7) or (Fields[0] <> Path) then
        Continue;
      if (Fields[4] = 'global') and (Fields[5] = '') then
      begin
        Builtins := Builtins + 1;
        Continue;
      end;
      Line := StrToIntDef(Fields[1], 0) - 1;
      Col := StrToIntDef(Fields[2], 0) - 1;
      if (Line < 0) or (Line >= Starts.Count) then
        Continue;
      Off := Starts[Line] + Col;
      Compared := Compared + 1;
      Want := Fields[4] + ' ' + LowerCase(Fields[5]) + ' ' + LowerCase(Fields[6]);
      if Fields[4] = 'local' then
        Want := 'local ' + LowerCase(Fields[6]);
      T := Finder.Find(Path, Text, Off);
      if not T.Found then
      begin
        Unresolved := Unresolved + 1;
        Got := 'unresolved';
      end
      else
      begin
        Id := Finder.Identity(T.Path, '', T.Offset, Fields[3]);
        Got := Id.Kind + ' ' + LowerCase(Id.UnitName) + ' ' + LowerCase(Id.Qualified);
        if Id.Kind = 'local' then
          Got := 'local ' + LowerCase(Id.Qualified);
      end;
      if Got = Want then
        Agreed := Agreed + 1
      else if Shown < Show then
      begin
        Shown := Shown + 1;
        K := Off;
        WriteLn(Path, ':', Fields[1], ':', Fields[2], ' ', Fields[3], ': compiler ', Want, '; hexagram ', Got);
      end;
    end;
  end;
  WriteLn(Files.Count, ' files (', Failed, ' not compiled), ', Compared, ' names compared, ', Builtins,
    ' builtins left out');
  if Compared > 0 then
    WriteLn('agreed ', Agreed, ' (', Format('%.2f', [100.0 * Agreed / Compared]), '%), unresolved ', Unresolved,
      ', different ', Compared - Agreed - Unresolved);
  if (Compared > 0) and (Agreed * 100 >= Compared * 99) then
    Result := 0
  else
    Result := 1;
end;

function RunParseBench(): Int;
var
  Text, Typed: string;
  I, At, Hits: Int;
  T0, T, Best: Int64;
  G: TGreen;
  R: TReparse;
  Toks: TList<TLexToken>;
  Idents: TList<Int>;
  Times: TList<Int64>;
  Seed: UInt32;
begin
  if ParamCount() < 2 then
  begin
    Usage();
    Exit(2);
  end;
  Text := TLocalFileSystem.Create().ReadText(ParamStr(2));
  Best := High(Int64);
  for I := 1 to 10 do
  begin
    T0 := MonotonicNowNs();
    Parse(Text);
    T := MonotonicNowNs() - T0;
    if T < Best then
      Best := T;
  end;
  WriteLn(ParamStr(2), ': ', Length(Text), ' bytes; full parse ', Format('%.2f', [Best / 1000000]), ' ms');
  G := Parse(Text);
  Toks := Lex(Text);
  Idents := TList<Int>.Create();
  for I := 0 to Toks.Count - 1 do
    if Toks[I].Kind = skIdent then
      Idents.Add(Toks[I].Start);
  Times := TList<Int64>.Create();
  Hits := 0;
  Seed := 1;
  if Idents.Count > 0 then
    for I := 1 to 200 do
    begin
      Seed := Seed xor (Seed shl 13);
      Seed := Seed xor (Seed shr 17);
      Seed := Seed xor (Seed shl 5);
      At := Idents[Int(Seed mod UInt32(Idents.Count))];
      Typed := Copy(Text, 0, At) + 'x' + Copy(Text, At, Length(Text));
      T0 := MonotonicNowNs();
      R := Reparse(G, Typed, At, 0, 1);
      Times.Add(MonotonicNowNs() - T0);
      if R.Incremental then
        Hits := Hits + 1;
    end;
  if Times.Count > 0 then
  begin
    { Insertion sort: two hundred numbers. }
    for I := 1 to Times.Count - 1 do
    begin
      T := Times[I];
      At := I - 1;
      while (At >= 0) and (Times[At] > T) do
      begin
        Times[At + 1] := Times[At];
        At := At - 1;
      end;
      Times[At + 1] := T;
    end;
    WriteLn('keystroke re-parse: median ', Format('%.2f', [Times[Times.Count div 2] / 1000000]),
      ' ms, slowest ', Format('%.2f', [Times[Times.Count - 1] / 1000000]), ' ms; ',
      Hits, ' of ', Times.Count, ' incremental');
  end;
  Result := 0;
end;

{ Sorts ATimes (nanoseconds) and gives its median, the 95th percentile and
  the slowest, in milliseconds. }
function Spread(ATimes: TList<Int64>): string;
begin
  ATimes.Sort((A, B) -> Ord(A > B) - Ord(A < B));
  if ATimes.Count = 0 then
    Exit('no samples');
  Result := 'median ' + Format('%.2f', [ATimes[ATimes.Count div 2] / 1000000]) + ' ms, 95th ' +
    Format('%.2f', [ATimes[(ATimes.Count * 95) div 100] / 1000000]) + ' ms, slowest ' +
    Format('%.2f', [ATimes[ATimes.Count - 1] / 1000000]) + ' ms (' + IntToStr(ATimes.Count) + ' samples)';
end;

{ rename-check: the Phase 5 exit check for Rename.  The project is copied
  (without its build output) to a scratch directory; there, declarations
  chosen at random from its sources are renamed one after another as the
  IDE would (PlanRename, every file it touches written), and after each
  batch the copy is built.  A failed build names the batch's renames and
  stops; at the end the goal (test, by default) is run.  Exit 0 when every
  build and the goal succeed. }
function RunRenameCheck(): Int;
var
  I, Count, Batch, Done, Refused, Pick, Places, Dot: Int;
  Src, Copy_, F, Goal, Text, NewName, Path, Line: string;
  Seed: UInt32;
  Runner: IProcessRunner;
  Fs: TLocalFileSystem;
  Tool: IBuildTool;
  P: TProject;
  R: TProcessResult;
  Files: TList<TProjectFile>;
  Own: TList<string>;
  Texts: TDictionary<string, string>;
  X: TCodeIndex;
  Items: TList<TOutlineItem>;
  It: TOutlineItem;
  Plan: TRenamePlan;
  BatchLog: TList<string>;
  Entry: TDirEntry;

  function NextRandom(): UInt32;
  begin
    Seed := Seed xor (Seed shl 13);
    Seed := Seed xor (Seed shr 17);
    Seed := Seed xor (Seed shl 5);
    Result := Seed;
  end;

  function Build(const AGoal: string): Boolean;
  var
    D: TList<TDiagnostic>;
    K, Shown: Int;
  begin
    R := Tool.RunGoal(F, AGoal, '', Args([]));
    Result := R.ExitCode = 0;
    if Result then
      Exit;
    WriteLn(AGoal, ' failed after:');
    for Line in BatchLog do
      WriteLn('  ', Line);
    D := ParseDiagnostics(AllOutput(R), P, CollectProjectFiles(P, Fs));
    Shown := 0;
    for K := 0 to D.Count - 1 do
      if (D[K].Severity = dsError) and (Shown < 10) then
      begin
        WriteLn('  error ', D[K].Path, ':', D[K].Line + 1, ':', D[K].Col + 1, ': ', D[K].Message);
        Shown := Shown + 1;
      end;
    if Shown = 0 then
      WriteLn(System.Copy(AllOutput(R), Length(AllOutput(R)) - 3000, 3000));
  end;

begin
  if ParamCount() < 2 then
  begin
    Usage();
    Exit(2);
  end;
  Src := ExcludeTrailingPathDelimiter(ExpandFileName(ParamStr(2)));
  Count := 50;
  Batch := 10;
  Seed := 20261214;
  Goal := 'test';
  I := 3;
  while I <= ParamCount() do
  begin
    if (ParamStr(I) = '--count') and (I < ParamCount()) then
    begin
      Count := StrToInt(ParamStr(I + 1));
      I := I + 1;
    end
    else if (ParamStr(I) = '--batch') and (I < ParamCount()) then
    begin
      Batch := StrToInt(ParamStr(I + 1));
      I := I + 1;
    end
    else if (ParamStr(I) = '--seed') and (I < ParamCount()) then
    begin
      Seed := UInt32(StrToInt(ParamStr(I + 1)));
      I := I + 1;
    end
    else if (ParamStr(I) = '--goal') and (I < ParamCount()) then
    begin
      Goal := ParamStr(I + 1);
      I := I + 1;
    end;
    I := I + 1;
  end;
  Runner := TLocalProcessRunner.Create();
  Fs := TLocalFileSystem.Create();
  Copy_ := JoinPath(GetTempDir(), 'hexagram-rename-check');
  Runner.Run('rm', Args(['-rf', Copy_]));
  R := Runner.Run('rsync', Args(['-a', '--no-specials', '--no-devices', '--exclude', 'target', '--exclude', '.git', '--exclude', '.codegraph', Src + '/', Copy_ + '/']));
  if R.ExitCode <> 0 then
  begin
    WriteLn(StdErr, 'hexagram-cli: cannot copy ', Src, ': ', AllOutput(R));
    Exit(1);
  end;
  WriteLn('copied ', Src, ' to ', Copy_);
  F := JoinPath(Copy_, 'project.xml');
  Tool := TPasBuildTool.Create(Runner, DefaultPasBuild(), DefaultBlaiseCompiler());
  try
    P := Tool.Resolve(F, Args([]));
  except
    on E: EBuildToolError do
    begin
      WriteLn(StdErr, 'hexagram-cli: ', E.Message);
      Exit(1);
    end;
  end;
  { Indexed as the IDE indexes: the project's files, its libraries and the
    toolchain's units (TList<T> and the like are needed to resolve the
    project's own names).  Only the project's own sources are renamed. }
  Files := CollectProjectFiles(P, Fs);
  Own := TList<string>.Create();
  Texts := TDictionary<string, string>.Create();
  X := TCodeIndex.Create();
  for I := 0 to Files.Count - 1 do
    if LowerCase(ExtractFileExt(Files[I].Path)) = '.pas' then
    begin
      Text := Fs.ReadText(Files[I].Path);
      Texts[Files[I].Path] := Text;
      X.Update(Files[I].Path, Text);
      if not Files[I].ReadOnly then
        Own.Add(Files[I].Path);
    end;
  for Line in CompilerUnitPaths(Runner, DefaultBlaiseCompiler()) do
    if Fs.IsDirectory(Line) then
      for Entry in Fs.List(Line) do
        if not Entry.IsDir and (LowerCase(ExtractFileExt(Entry.Name)) = '.pas') then
        begin
          Path := JoinPath(Line, Entry.Name);
          if not Texts.ContainsKey(Path) then
          begin
            Text := Fs.ReadText(Path);
            Texts[Path] := Text;
            X.Update(Path, Text);
          end;
        end;
  WriteLn(Own.Count, ' source files');
  Done := 0;
  Refused := 0;
  BatchLog := TList<string>.Create();
  for I := 1 to Count do
  begin
    Path := Own[Int(NextRandom() mod UInt32(Own.Count))];
    Items := Outline(Parse(Texts[Path]));
    if Items.Count = 0 then
      Continue;
    It := Items[Int(NextRandom() mod UInt32(Items.Count))];
    { A method's implementation is listed as TFoo.Bar: the method's name. }
    Pick := It.Offset;
    Dot := -1;
    for Places := 0 to Length(It.Name) - 1 do
      if It.Name[Places] = Ord('.') then
        Dot := Places;
    if Dot >= 0 then
    begin
      Pick := Pick + Dot + 1;
      It.Name := System.Copy(It.Name, Dot + 1, Length(It.Name) - Dot - 1);
    end;
    NewName := It.Name + 'Rn' + IntToStr(I);
    Plan := PlanRename(X, Path, Texts[Path], Pick, NewName,
      function (const APath: string; out AText: string): Boolean
      begin
        Result := Texts.TryGetValue(APath, AText);
      end,
      function (const APath: string): Boolean
      begin
        Result := Own.IndexOf(APath) < 0;
      end);
    if not Plan.Ok then
    begin
      Refused := Refused + 1;
      WriteLn('refused ', It.Name, ' in ', ExtractFileName(Path), ': ', Plan.Problem);
      Continue;
    end;
    Places := 0;
    for Line in Plan.Offsets.Keys() do
    begin
      Text := RenamedText(Texts[Line], Plan, Line);
      Texts[Line] := Text;
      Fs.WriteText(Line, Text);
      X.Update(Line, Text);
      Places := Places + Plan.Offsets[Line].Count;
    end;
    Done := Done + 1;
    BatchLog.Add(Plan.OldName + ' -> ' + NewName + ' (' + ExtractFileName(Path) + ', ' + IntToStr(Places) +
      ' places in ' + IntToStr(Plan.Offsets.Count) + ' files)');
    WriteLn('renamed ', BatchLog[BatchLog.Count - 1]);
    if BatchLog.Count >= Batch then
    begin
      if not Build('compile') then
        Exit(1);
      WriteLn('compile succeeded');
      BatchLog.Clear();
    end;
  end;
  if not Build(Goal) then
    Exit(1);
  WriteLn(Done, ' renamed, ', Refused, ' refused; ', Goal, ' succeeded');
  Result := 0;
end;

{ The Phase 4 performance targets (docs/plan.adoc, "Code graph"), over the
  Pascal sources of the given directories: Search Everywhere's symbol
  query, Go to Declaration, and what follows a keystroke in the largest
  unit (incremental re-parse, syntax errors, index update). }
function RunBench(): Int;
const
  Patterns: array[0..11] of string = ('T', 'TC', 'TCo', 'TCod', 'TCode', 'parse', 'bwcode',
    'tlist.add', 'x', 'Update', 'IntToStr', 'zzqq');
var
  Compiler, P, Text, Typed, Largest, LargestText: string;
  Inputs, UnitDirs, Files, Found: TList<string>;
  Fs: TLocalFileSystem;
  X: TCodeIndex;
  I, J, At, Lines, MaxLines: Int;
  T0: Int64;
  Times: TList<Int64>;
  Toks: TList<TLexToken>;
  Idents: TList<Int>;
  Seed: UInt32;
  G: TGreen;
  R: TReparse;
  T: TDeclTarget;
  Resolved: Int;
  Units: TUnitSourceFunc;
  Copies, C: Int;
  Worst: Int64;
  WorstPattern: string;
  TParse, TErrors, TUpdate: TList<Int64>;
  Mid, NearLines: Int;
  Near, NearText: string;
  Comp: TCompletion;
  WorstPath: string;
  WorstAt: Int;
  UnitNs: Int64;

  function BenchRandom(): UInt32;
  begin
    Seed := Seed xor (Seed shl 13);
    Seed := Seed xor (Seed shr 17);
    Seed := Seed xor (Seed shl 5);
    Result := Seed;
  end;

  { A keystroke at random identifiers of APath: each stage timed. }
  procedure Keystrokes(const APath, AText: string; ALines: Int);
  var
    K, Pos0: Int;
    G0: TGreen;
    R0: TReparse;
    Ts: TList<TLexToken>;
    Ids: TList<Int>;
    S0: Int64;
    TypedText: string;
    Whole: TList<Int64>;
  begin
    G0 := Parse(AText);
    Ts := Lex(AText);
    Ids := TList<Int>.Create();
    for K := 0 to Ts.Count - 1 do
      if Ts[K].Kind = skIdent then
        Ids.Add(Ts[K].Start);
    TParse := TList<Int64>.Create();
    TErrors := TList<Int64>.Create();
    TUpdate := TList<Int64>.Create();
    Whole := TList<Int64>.Create();
    for K := 1 to 50 do
    begin
      Pos0 := Ids[Int(BenchRandom() mod UInt32(Ids.Count))];
      TypedText := Copy(AText, 0, Pos0) + 'x' + Copy(AText, Pos0, Length(AText));
      S0 := MonotonicNowNs();
      R0 := Reparse(G0, TypedText, Pos0, 0, 1);
      TParse.Add(MonotonicNowNs() - S0);
      S0 := MonotonicNowNs();
      SyntaxErrors(R0.Tree);
      TErrors.Add(MonotonicNowNs() - S0);
      S0 := MonotonicNowNs();
      X.Update(APath, TypedText, R0.Tree);
      TUpdate.Add(MonotonicNowNs() - S0);
      Whole.Add(TParse[TParse.Count - 1] + TErrors[TErrors.Count - 1] + TUpdate[TUpdate.Count - 1]);
    end;
    WriteLn('Keystroke in ', ExtractFileName(APath), ' (', ALines, ' lines): ', Spread(Whole), '; target 20 ms');
    WriteLn('  re-parse ', Spread(TParse));
    WriteLn('  syntax errors ', Spread(TErrors));
    WriteLn('  index update ', Spread(TUpdate));
  end;


begin
  Compiler := DefaultBlaiseCompiler();
  Copies := 1;
  Inputs := TList<string>.Create();
  I := 2;
  while I <= ParamCount() do
  begin
    if (ParamStr(I) = '--compiler') and (I < ParamCount()) then
    begin
      Compiler := ParamStr(I + 1);
      I := I + 1;
    end
    else if (ParamStr(I) = '--copies') and (I < ParamCount()) then
    begin
      Copies := StrToIntDef(ParamStr(I + 1), 1);
      I := I + 1;
    end
    else
      Inputs.Add(ExpandFileName(ParamStr(I)));
    I := I + 1;
  end;
  if Inputs.Count = 0 then
  begin
    Usage();
    Exit(2);
  end;
  Fs := TLocalFileSystem.Create();
  Files := TList<string>.Create();
  UnitDirs := TList<string>.Create();
  for I := 0 to Inputs.Count - 1 do
    for P in FindFiles(Inputs[I], '*.pas') do
    begin
      Files.Add(P);
      if UnitDirs.IndexOf(ExtractFileDir(P)) < 0 then
        UnitDirs.Add(ExtractFileDir(P));
    end;
  for P in CompilerUnitPaths(TLocalProcessRunner.Create(), Compiler) do
    if UnitDirs.IndexOf(P) < 0 then
      UnitDirs.Add(P);

  { The index, as a window builds it (no store). }
  X := TCodeIndex.Create();
  MaxLines := 0;
  Largest := '';
  NearLines := 0;
  Near := '';
  T0 := MonotonicNowNs();
  for P in Files do
  begin
    try
      Text := Fs.ReadText(P);
    except
      on E: Exception do
        Continue;
    end;
    X.Update(P, Text);
    { Copies under other paths: a bigger index for the symbol queries. }
    for C := 2 to Copies do
      X.Update('/copy' + IntToStr(C) + P, Text);
    Lines := 0;
    for J := 0 to Length(Text) - 1 do
      if Text[J] = 10 then
        Lines := Lines + 1;
    if Lines > MaxLines then
    begin
      MaxLines := Lines;
      Largest := P;
      LargestText := Text;
    end;
    { The unit closest to 5,000 lines, the target's size. }
    if (Near = '') or (Abs(Lines - 5000) < Abs(NearLines - 5000)) then
    begin
      NearLines := Lines;
      Near := P;
      NearText := Text;
    end;
  end;
  WriteLn(X.FileCount(), ' files, ', X.SymbolCount(), ' symbols, indexed in ',
    Format('%.2f', [(MonotonicNowNs() - T0) / 1000000000.0]), ' s');

  { Search Everywhere: the symbols for a pattern, as typed (target 50 ms). }
  Times := TList<Int64>.Create();
  Worst := 0;
  WorstPattern := '';
  for I := 1 to 5 do
    for P in Patterns do
    begin
      T0 := MonotonicNowNs();
      X.FindSymbols(P, False, 100);
      Times.Add(MonotonicNowNs() - T0);
      if Times[Times.Count - 1] > Worst then
      begin
        Worst := Times[Times.Count - 1];
        WorstPattern := P;
      end;
    end;
  WriteLn('Search Everywhere symbols: ', Spread(Times), ' (slowest for ''', WorstPattern, '''); target 50 ms');

  { Go to Declaration on names chosen at random in random files, each a
    fresh look-up as the IDE makes it (target 50 ms). }
  Units := function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    var
      D: string;
    begin
      for D in UnitDirs do
      begin
        APath := D + '/' + AUnit + '.pas';
        if not Fs.Exists(APath) then
          APath := D + '/' + LowerCase(AUnit) + '.pas';
        if Fs.Exists(APath) then
        begin
          AText := Fs.ReadText(APath);
          Exit(True);
        end;
      end;
      Result := False;
    end;
  Seed := 2463534242;
  Times := TList<Int64>.Create();
  Resolved := 0;
  Worst := 0;
  WorstPattern := '';
  while Times.Count < 300 do
  begin
    P := Files[Int(BenchRandom() mod UInt32(Files.Count))];
    Text := Fs.ReadText(P);
    Toks := Lex(Text);
    Idents := TList<Int>.Create();
    for J := 0 to Toks.Count - 1 do
      if Toks[J].Kind = skIdent then
        Idents.Add(Toks[J].Start);
    if Idents.Count = 0 then
      Continue;
    At := Idents[Int(BenchRandom() mod UInt32(Idents.Count))];
    T0 := MonotonicNowNs();
    T := FindDeclaration(P, Text, At, Units);
    Times.Add(MonotonicNowNs() - T0);
    if T.Found then
      Resolved := Resolved + 1;
    if Times[Times.Count - 1] > Worst then
    begin
      Worst := Times[Times.Count - 1];
      J := At;
      while (J < Length(Text)) and (((Text[J] >= 48) and (Text[J] <= 57)) or ((Text[J] >= 65) and (Text[J] <= 90)) or
        ((Text[J] >= 97) and (Text[J] <= 122)) or (Text[J] = 95)) do
        J := J + 1;
      WorstPattern := Copy(Text, At, J - At) + ' in ' + ExtractFileName(P) + ', declared in ' + ExtractFileName(T.Path);
    end;
  end;
  WriteLn('Go to Declaration: ', Spread(Times), ', ', Resolved, ' resolved (slowest: ', WorstPattern,
    '); target 50 ms');

  { Completion as a name is typed: at identifiers chosen at random, after
    their first letter (a member after a dot), each a fresh look-up as the
    editor makes it (target 100 ms). }
  Times := TList<Int64>.Create();
  Worst := 0;
  WorstPattern := '';
  Resolved := 0;
  while Times.Count < 300 do
  begin
    P := Files[Int(BenchRandom() mod UInt32(Files.Count))];
    Text := Fs.ReadText(P);
    Toks := Lex(Text);
    Idents := TList<Int>.Create();
    for J := 0 to Toks.Count - 1 do
      if Toks[J].Kind = skIdent then
        Idents.Add(Toks[J].Start);
    if Idents.Count = 0 then
      Continue;
    At := Idents[Int(BenchRandom() mod UInt32(Idents.Count))];
    { The editor has the file's tree already. }
    G := Parse(Text);
    T0 := MonotonicNowNs();
    Comp := CompletionAt(P, Text, At + 1, Units, G);
    Times.Add(MonotonicNowNs() - T0);
    if Comp.Ok and (At > 0) and (Text[At - 1] = Ord('.')) and Comp.Members and (Comp.Items.Count > 0) then
      Resolved := Resolved + 1;
    if Times[Times.Count - 1] > Worst then
    begin
      Worst := Times[Times.Count - 1];
      WorstPath := P;
      WorstAt := At + 1;
      J := At;
      while (J < Length(Text)) and (((Text[J] >= 48) and (Text[J] <= 57)) or ((Text[J] >= 65) and (Text[J] <= 90)) or
        ((Text[J] >= 97) and (Text[J] <= 122)) or (Text[J] = 95)) do
        J := J + 1;
      WorstPattern := Copy(Text, At, 1) + '| of ' + Copy(Text, At, J - At) + ' in ' + ExtractFileName(P) + ', ' +
        IntToStr(Comp.Items.Count) + ' names';
    end;
  end;
  WriteLn('Completion: ', Spread(Times), ', ', Resolved, ' member lists (slowest: ', WorstPattern,
    '); target 100 ms');
  { The slowest was a first look-up, parsing the units its file uses;
    they are kept, as in the IDE. }
  Text := Fs.ReadText(WorstPath);
  G := Parse(Text);
  UnitNs := 0;
  T0 := MonotonicNowNs();
  CompletionAt(WorstPath, Text, WorstAt,
    function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    var
      U0: Int64;
    begin
      U0 := MonotonicNowNs();
      Result := Units(AFrom, AUnit, APath, AText);
      UnitNs := UnitNs + MonotonicNowNs() - U0;
    end, G);
  WriteLn('  the slowest again, its units parsed: ', Format('%.2f', [(MonotonicNowNs() - T0) / 1000000.0]), ' ms',
    ' (finding and reading units ', Format('%.2f', [UnitNs / 1000000.0]), ' ms)');

  { A keystroke: in the unit nearest the target's 5,000 lines, and in the
    largest (as an editor runs them: incremental re-parse, syntax errors,
    the index update). }
  Keystrokes(Near, NearText, NearLines);
  Keystrokes(Largest, LargestText, MaxLines);
  Result := 0;
end;

function StateName(AState: TVcsFileState): string;
begin
  case AState of
    vfsModified: Result := 'modified';
    vfsAdded: Result := 'added';
    vfsDeleted: Result := 'deleted';
    vfsRenamed: Result := 'renamed';
    vfsUntracked: Result := 'untracked';
    vfsIgnored: Result := 'ignored';
    vfsConflicted: Result := 'conflicted';
  else
    Result := 'unmodified';
  end;
end;

function ChangesText(AChanges: TList<TLineChange>): string;
var
  C: TLineChange;
begin
  Result := '';
  for C in AChanges do
  begin
    if Result <> '' then
      Result := Result + ' ';
    case C.Kind of
      lcAdded: Result := Result + 'A' + IntToStr(C.Line) + '+' + IntToStr(C.Count);
      lcModified: Result := Result + 'M' + IntToStr(C.Line) + '+' + IntToStr(C.Count);
      lcDeleted: Result := Result + 'D' + IntToStr(C.Line) + '-' + IntToStr(C.BaseCount);
    end;
  end;
  if Result = '' then
    Result := 'unchanged';
end;

function RunVcs(): Int;
var
  Runner: TLocalProcessRunner;
  Dir, Root, P, Rel, Head, Line: string;
  Repo: TGitRepository;
  S: TVcsStatus;
  Paths: TList<string>;
  I: Int;
  Fs: TLocalFileSystem;
begin
  if ParamCount() < 2 then
  begin
    Usage();
    Exit(2);
  end;
  Dir := ParamStr(2);
  if not IsAbsolutePath(Dir) then
    Dir := NormalisePath(JoinPath(GetCurrentDir(), Dir));
  Runner := TLocalProcessRunner.Create();
  Root := TGitRepository.Discover(Runner, 'git', Dir);
  if Root = '' then
  begin
    WriteLn(StdErr, 'hexagram-cli: not in a Git working tree: ', Dir);
    Exit(1);
  end;
  Repo := TGitRepository.Create(Runner, 'git', Root);
  try
    S := Repo.Status();
  except
    on E: EVcsError do
    begin
      WriteLn(StdErr, 'hexagram-cli: ', E.Message);
      Exit(1);
    end;
  end;
  if S.Branch.Detached then
    Line := 'branch (detached at ' + Copy(S.Branch.Oid, 0, 8) + ')'
  else
    Line := 'branch ' + S.Branch.Head;
  if S.Branch.Upstream <> '' then
    Line := Line + ' tracking ' + S.Branch.Upstream + ' +' + IntToStr(S.Branch.Ahead) + ' -' + IntToStr(S.Branch.Behind);
  WriteLn(Line);
  Paths := TList<string>.Create();
  for P in S.Files.Keys() do
    Paths.Add(P);
  Paths.Sort((A, B) -> CompareStr(A, B));
  for P in Paths do
    if S.OriginalPath(P) <> '' then
      WriteLn(StateName(S.StateOf(P)), ' ', P, ' (from ', S.OriginalPath(P), ')')
    else
      WriteLn(StateName(S.StateOf(P)), ' ', P);
  Fs := TLocalFileSystem.Create();
  for I := 3 to ParamCount() do
  begin
    P := ParamStr(I);
    if not IsAbsolutePath(P) then
      P := NormalisePath(JoinPath(GetCurrentDir(), P));
    Rel := Repo.RelativePath(P);
    if (Rel = '') or not Repo.HeadContent(Rel, Head) then
      WriteLn('lines ', ParamStr(I), ': not in HEAD')
    else
      WriteLn('lines ', Rel, ': ', ChangesText(LineChanges(Head, Fs.ReadText(P))));
  end;
  Result := 0;
end;

{ The working tree holding APath (a file or directory), or nil, having
  said why. }
function OpenRepository(const APath: string; out ARepo: TGitRepository): Boolean;
var
  Runner: TLocalProcessRunner;
  Dir, Root: string;
begin
  ARepo := nil;
  Dir := APath;
  if not DirectoryExists(Dir) then
    Dir := ExtractFileDir(Dir);
  Runner := TLocalProcessRunner.Create();
  Root := TGitRepository.Discover(Runner, 'git', Dir);
  Result := Root <> '';
  if Result then
    ARepo := TGitRepository.Create(Runner, 'git', Root)
  else
    WriteLn(StdErr, 'hexagram-cli: not in a Git working tree: ', Dir);
end;

function AbsoluteArg(AIndex: Int): string;
begin
  Result := ParamStr(AIndex);
  if not IsAbsolutePath(Result) then
    Result := NormalisePath(JoinPath(GetCurrentDir(), Result));
end;

{ Each line of the file as HEAD has it: its number, the commit's short
  hash, the date and author the IDE annotates it with, and the commit's
  summary. }
function RunBlame(): Int;
var
  Path, Rel: string;
  Repo: TGitRepository;
  B: TBlame;
  I: Int;
  C: TBlameCommit;
begin
  if ParamCount() < 2 then
  begin
    Usage();
    Exit(2);
  end;
  Path := AbsoluteArg(2);
  if not OpenRepository(Path, Repo) then
    Exit(1);
  Rel := Repo.RelativePath(Path);
  try
    B := Repo.Blame(Rel);
  except
    on E: EVcsError do
    begin
      WriteLn(StdErr, 'hexagram-cli: ', E.Message);
      Exit(1);
    end;
  end;
  for I := 0 to B.Lines.Count - 1 do
  begin
    C := B.Lines[I];
    WriteLn(I + 1, ' ', Copy(C.Hash, 0, 8), ' ', FormatDate(C.AuthorTime, C.AuthorTz), ' ',
      ShortAuthor(C.Author, 24), ' | ', C.Summary);
  end;
  Result := 0;
end;

{ A graph row as text: '*' at the commit's lane, '|' where a lane passes
  it, trailing spaces dropped. }
function GraphText(G: TGraphRow): string;
var
  I: Int;
  E: TGraphEdge;
  Through: Boolean;
begin
  Result := '';
  for I := 0 to G.Width - 1 do
  begin
    Through := False;
    for E in G.Top do
      if (E.FromLane = I) and (E.ToLane = I) and (I <> G.Lane) then
        Through := True;
    if I = G.Lane then
      Result := Result + '*'
    else if Through then
      Result := Result + '|'
    else
      Result := Result + ' ';
  end;
  Result := TrimRight(Result);
end;

{ The log as the Git tool window shows it: the graph, the short hash, the
  subject and the refs; with --files, each commit's changed files. }
function RunLog(): Int;
var
  Repo: TGitRepository;
  Commits: TList<TCommit>;
  Rows: TList<TGraphRow>;
  Max, I: Int;
  Files: Boolean;
  C: TCommit;
  F: TCommitFile;
  Line, Parent: string;
const
  Kinds: array[TCommitFileKind] of string = ('M', 'A', 'D', 'R', 'C');
begin
  if ParamCount() < 2 then
  begin
    Usage();
    Exit(2);
  end;
  Max := 2000;
  Files := False;
  I := 3;
  while I <= ParamCount() do
  begin
    if (ParamStr(I) = '-n') and (I < ParamCount()) then
    begin
      Max := StrToIntDef(ParamStr(I + 1), Max);
      I := I + 1;
    end
    else if ParamStr(I) = '--files' then
      Files := True;
    I := I + 1;
  end;
  if not OpenRepository(AbsoluteArg(2), Repo) then
    Exit(1);
  try
    Commits := Repo.Log(Max);
  except
    on E: EVcsError do
    begin
      WriteLn(StdErr, 'hexagram-cli: ', E.Message);
      Exit(1);
    end;
  end;
  Rows := LayoutGraph(Commits);
  for I := 0 to Commits.Count - 1 do
  begin
    C := Commits[I];
    Line := GraphText(Rows[I]) + ' ' + C.ShortHash() + ' ' + C.Subject;
    if C.Refs.Count > 0 then
      Line := Line + ' (' + JoinList(C.Refs, ', ') + ')';
    WriteLn(Line);
    if Files then
    begin
      Parent := '';
      if C.Parents.Count > 0 then
        Parent := C.Parents[0];
      for F in Repo.CommitFiles(C.Hash, Parent) do
        if F.OldPath <> '' then
          WriteLn('    ', Kinds[F.Kind], ' ', F.Path, ' (from ', F.OldPath, ')')
        else
          WriteLn('    ', Kinds[F.Kind], ' ', F.Path);
    end;
  end;
  Result := 0;
end;

{ The repository-relative path of file argument AIndex (relative to the
  current directory); '' when it is outside ARepo, having said so. }
function RepoPathArg(ARepo: TGitRepository; AIndex: Int): string;
begin
  Result := ARepo.RelativePath(AbsoluteArg(AIndex));
  if Result = '' then
    WriteLn(StdErr, 'hexagram-cli: not in the working tree: ', ParamStr(AIndex));
end;

{ Commit the files named, as the Commit tool window does: only those,
  as they are on disk (git commit --only), adding untracked ones. }
function RunCommit(): Int;
var
  Repo: TGitRepository;
  Paths: TList<string>;
  Partial: TDictionary<string, string>;
  Fs: IFileSystem;
  Msg, Rel: string;
  HasMsg, Amend: Boolean;
  I: Int;
begin
  if ParamCount() < 2 then
  begin
    Usage();
    Exit(2);
  end;
  if not OpenRepository(AbsoluteArg(2), Repo) then
    Exit(1);
  Fs := TLocalFileSystem.Create();
  Repo.Files := Fs;
  Partial := TDictionary<string, string>.Create();
  Paths := TList<string>.Create();
  Msg := '';
  HasMsg := False;
  Amend := False;
  I := 3;
  while I <= ParamCount() do
  begin
    if (ParamStr(I) = '-m') and (I < ParamCount()) then
    begin
      Msg := ParamStr(I + 1);
      HasMsg := True;
      I := I + 1;
    end
    else if ParamStr(I) = '--amend' then
      Amend := True
    { Part of a file, as the Commit tool window commits it: the text of
      <file> to commit, read from <text-file>. }
    else if (ParamStr(I) = '--part') and (I + 1 < ParamCount()) then
    begin
      Rel := RepoPathArg(Repo, I + 1);
      if Rel = '' then
        Exit(1);
      try
        Partial[Rel] := Fs.ReadText(ParamStr(I + 2));
      except
        on E: EFileError do
        begin
          WriteLn(StdErr, 'hexagram-cli: ', E.Message);
          Exit(1);
        end;
      end;
      I := I + 2;
    end
    else
    begin
      Rel := RepoPathArg(Repo, I);
      if Rel = '' then
        Exit(1);
      Paths.Add(Rel);
    end;
    I := I + 1;
  end;
  if not HasMsg then
  begin
    Usage();
    Exit(2);
  end;
  try
    Repo.Commit(Msg, Paths, Amend, Partial);
  except
    on E: EVcsError do
    begin
      WriteLn(StdErr, 'hexagram-cli: ', E.Message);
      Exit(1);
    end;
  end;
  Result := 0;
end;

{ The branches, as the branches popup lists them: '*' before the current
  one, then local or remote, the name, and a local one's upstream. }
function RunBranches(): Int;
var
  Repo: TGitRepository;
  B: TGitBranch;
  Mark, Kind: string;
begin
  if ParamCount() < 2 then
  begin
    Usage();
    Exit(2);
  end;
  if not OpenRepository(AbsoluteArg(2), Repo) then
    Exit(1);
  try
    for B in Repo.Branches() do
    begin
      if B.Current then
        Mark := '* '
      else
        Mark := '  ';
      if B.Remote then
        Kind := 'remote '
      else
        Kind := 'local ';
      if B.Upstream <> '' then
        WriteLn(Mark, Kind, B.Name, ' -> ', B.Upstream)
      else
        WriteLn(Mark, Kind, B.Name);
    end;
  except
    on E: EVcsError do
    begin
      WriteLn(StdErr, 'hexagram-cli: ', E.Message);
      Exit(1);
    end;
  end;
  Result := 0;
end;

{ Fetch, pull (fast-forward only) or push the current branch, as the
  IDE's Git menu does; for push, the commits sent first. }
function RunRemote(const AWhat: string): Int;
var
  Repo: TGitRepository;
  S: TVcsStatus;
  C: TCommit;
begin
  if ParamCount() < 2 then
  begin
    Usage();
    Exit(2);
  end;
  if not OpenRepository(AbsoluteArg(2), Repo) then
    Exit(1);
  try
    if AWhat = 'fetch' then
      Repo.Fetch()
    else if AWhat = 'pull' then
      Repo.Pull()
    else
    begin
      S := Repo.Status();
      for C in Repo.Outgoing(S.Branch, 100) do
        WriteLn('push ', C.Subject);
      Repo.Push(S.Branch, ParamStr(3) = '--force');
    end;
  except
    on E: EVcsError do
    begin
      WriteLn(StdErr, 'hexagram-cli: ', E.Message);
      Exit(1);
    end;
  end;
  Result := 0;
end;

{ Give the files named back as HEAD has them, as Rollback does. }
function RunRollback(): Int;
var
  Repo: TGitRepository;
  Paths: TList<string>;
  Rel: string;
  I: Int;
begin
  if ParamCount() < 3 then
  begin
    Usage();
    Exit(2);
  end;
  if not OpenRepository(AbsoluteArg(2), Repo) then
    Exit(1);
  Paths := TList<string>.Create();
  for I := 3 to ParamCount() do
  begin
    Rel := RepoPathArg(Repo, I);
    if Rel = '' then
      Exit(1);
    Paths.Add(Rel);
  end;
  try
    Repo.Rollback(Paths);
  except
    on E: EVcsError do
    begin
      WriteLn(StdErr, 'hexagram-cli: ', E.Message);
      Exit(1);
    end;
  end;
  Result := 0;
end;

begin
  if ParamCount() < 1 then
  begin
    Usage();
    Halt(2);
  end;
  if ParamStr(1) = '--version' then
  begin
    WriteLn('hexagram-cli ', HexagramVersion);
    Halt(0);
  end;
  if ParamStr(1) = 'project' then
    Halt(RunProject());
  if ParamStr(1) = 'build' then
    Halt(RunBuild());
  if ParamStr(1) = 'debug' then
    Halt(RunDebug());
  if ParamStr(1) = 'check' then
    Halt(RunCheck());
  if ParamStr(1) = 'parse-check' then
    Halt(RunParseCheck());
  if ParamStr(1) = 'rename-check' then
    Halt(RunRenameCheck());
  if ParamStr(1) = 'bench' then
    Halt(RunBench());
  if ParamStr(1) = 'parse-bench' then
    Halt(RunParseBench());
  if ParamStr(1) = 'resolve-check' then
    Halt(RunResolveCheck());
  if ParamStr(1) = 'token-check' then
    Halt(RunTokenCheck());
  if ParamStr(1) = 'index' then
    Halt(RunIndex());
  if ParamStr(1) = 'vcs' then
    Halt(RunVcs());
  if ParamStr(1) = 'blame' then
    Halt(RunBlame());
  if ParamStr(1) = 'log' then
    Halt(RunLog());
  if ParamStr(1) = 'commit' then
    Halt(RunCommit());
  if ParamStr(1) = 'rollback' then
    Halt(RunRollback());
  if ParamStr(1) = 'branches' then
    Halt(RunBranches());
  if (ParamStr(1) = 'fetch') or (ParamStr(1) = 'pull') or (ParamStr(1) = 'push') then
    Halt(RunRemote(ParamStr(1)));
  Usage();
  Halt(2);
end.
