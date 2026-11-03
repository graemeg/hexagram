{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Fakes of the build tool and process ports for the UI tests. }

unit hx.ui.fakes;

interface

uses
  SysUtils, Classes, Generics.Collections, hx.core.process, hx.project.model, hx.project.buildtool;

type
  { Records the goals it is asked for; answers with ExitCode and Output
    (by default a failed build with one compiler error). }
  TFakeBuildTool = class(IBuildTool)
  public
    Goals: string;
    ExitCode: Int;
    Output: string;
    constructor Create();
    function Resolve(const AProjectFile: string; const AProfiles: TArgs): TProject;
    function RunGoal(const AProjectFile, AGoal, AModule: string; const AProfiles: TArgs): TProcessResult;
  end;

  { A process that prints Chunks (lines starting "!" go to stderr), then
    echoes each line written to it as "got <line>" until its input is
    closed or it is stopped. }
  TFakeProcess = class(IRunningProcess)
  private
    FLock: TCriticalSection;
    FPending: TList<string>;
    FInputOpen: Boolean;
    FStopped: Boolean;
    FExitCode: Int;
  public
    Written: string;
    constructor Create(const AChunks: array of string; AExitCode: Int; AInteractive: Boolean);
    function Read(ATimeoutMs: Int32; out AOutput, AError: string): Boolean;
    function Write(const AData: string): Boolean;
    procedure CloseInput();
    function Running(): Boolean;
    function WaitForExit(): Int;
    procedure Terminate();
    procedure Kill();
  end;

  TFakeLauncher = class(IProcessLauncher)
  public
    Launched: TList<TProcessSpec>;
    Next: TFakeProcess;
    Fail: Boolean;
    constructor Create();
    function Launch(const ASpec: TProcessSpec): IRunningProcess;
  end;

implementation

constructor TFakeBuildTool.Create();
begin
  ExitCode := 1;
  Output := '[ERROR]   Semantic error: Undeclared identifier ''Foo'' at line 3 col 5 in app.util';
end;

function TFakeBuildTool.Resolve(const AProjectFile: string; const AProfiles: TArgs): TProject;
begin
  raise EBuildToolError.Create('not in this test');
end;

function TFakeBuildTool.RunGoal(const AProjectFile, AGoal, AModule: string; const AProfiles: TArgs): TProcessResult;
begin
  Goals := Goals + AGoal;
  if AModule <> '' then
    Goals := Goals + ' -m ' + AModule;
  Goals := Goals + ';';
  Result.ExitCode := ExitCode;
  Result.Output := Output;
  Result.Error := '';
end;

constructor TFakeProcess.Create(const AChunks: array of string; AExitCode: Int; AInteractive: Boolean);
var
  I: Int;
begin
  FLock := TCriticalSection.Create();
  FPending := TList<string>.Create();
  for I := 0 to Length(AChunks) - 1 do
    FPending.Add(AChunks[I]);
  FExitCode := AExitCode;
  FInputOpen := AInteractive;
end;

function TFakeProcess.Read(ATimeoutMs: Int32; out AOutput, AError: string): Boolean;
var
  S: string;
begin
  AOutput := '';
  AError := '';
  FLock.Enter();
  try
    if FPending.Count > 0 then
    begin
      S := FPending[0];
      FPending.Delete(0);
      if (Length(S) > 0) and (S[0] = 33) then
        AError := Copy(S, 1, Length(S) - 1)
      else
        AOutput := S;
      Exit(True);
    end;
    Result := FInputOpen and not FStopped;
  finally
    FLock.Leave();
  end;
end;

function TFakeProcess.Write(const AData: string): Boolean;
begin
  FLock.Enter();
  try
    Written := Written + AData;
    Result := FInputOpen and not FStopped;
    if Result then
      FPending.Add('got ' + AData);
  finally
    FLock.Leave();
  end;
end;

procedure TFakeProcess.CloseInput();
begin
  FLock.Enter();
  FInputOpen := False;
  FLock.Leave();
end;

function TFakeProcess.Running(): Boolean;
begin
  Result := not FStopped;
end;

function TFakeProcess.WaitForExit(): Int;
begin
  if FStopped then
    Result := 143
  else
    Result := FExitCode;
end;

procedure TFakeProcess.Terminate();
begin
  FLock.Enter();
  FStopped := True;
  FLock.Leave();
end;

procedure TFakeProcess.Kill();
begin
  Terminate();
end;

constructor TFakeLauncher.Create();
begin
  Launched := TList<TProcessSpec>.Create();
end;

function TFakeLauncher.Launch(const ASpec: TProcessSpec): IRunningProcess;
begin
  if Fail then
    raise EProcessError.Create('cannot start ' + ASpec.Executable + ': No such file or directory');
  Launched.Add(ASpec);
  if Next = nil then
    Next := TFakeProcess.Create(['hello' + #10], 0, False);
  Result := Next;
  Next := nil;
end;

end.
