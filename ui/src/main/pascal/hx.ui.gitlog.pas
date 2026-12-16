{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The Git tool window's log (docs/plan.adoc, "Git": log with graph,
  filters), as IntelliJ IDEA lays it out: the commits with their graph,
  branch and tag labels, author and date; a filter over the messages,
  authors and hashes; and beside them the chosen commit's message and the
  files it changed. }

unit hx.ui.gitlog;

interface

uses
  SysUtils, Generics.Collections, bui.core.colour, bui.core.geometry, bui.core.signals,
  bui.graphics.canvas, bui.graphics.paint, bui.graphics.stroke, bui.text.layout,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts, bui.toolkit.theme,
  bui.widgets.basic, bui.widgets.edit, bui.widgets.views, bui.widgets.containers, bui.widgets.scrollarea,
  hx.vcs.log, hx.vcs.graph, hx.vcs.git;

const
  { The commits the log reads, newest first. }
  LogLimit = 2000;

type
  { What a worker read: the log, or a commit's files; Error is git's
    complaint, '' when it answered. }
  TLogResult = class
  public
    Commits: TList<TCommit>;
    Error: string;
    { The path whose history it is; '' for the whole log. }
    Path: string;
  end;

  TFilesResult = class
  public
    Hash: string;
    Files: TList<TCommitFile>;
    Error: string;
  end;

  { The commits, one a row: the graph (none while filtered), the refs as
    labels, the subject, then the author and date at the right. }
  TCommitList = class(TRowView)
  private
    FAll: TList<TCommit>;
    FGraph: TList<TGraphRow>;
    { The rows shown: indexes into FAll. }
    FShown: TList<Int>;
    FFiltered: Boolean;
    FNoGraph: Boolean;
    procedure PaintGraph(ACanvas: ICanvas; G: TGraphRow; const R: TRectF);
    function PaintRefs(ACanvas: ICanvas; C: TCommit; X: Float32; const R: TRectF): Float32;
  protected
    function RowCount(): Int; override;
    function RowText(ARow: Int): string; override;
    procedure PaintRow(ACanvas: ICanvas; ARow: Int; const R: TRectF; ASelected: Boolean); override;
  public
    constructor Create(AParent: TWidget);
    { AGraph: lay out the graph (not for a path's history, whose commits
      are not linked as their parents say). }
    procedure SetCommits(ACommits: TList<TCommit>; AGraph: Boolean = True);
    { Show the commits matching AFilter (TCommit.Matches). }
    procedure Filter(const AFilter: string);
    { The commit in row ARow; nil when there is none. }
    function CommitAt(ARow: Int): TCommit;
    { The row of the commit whose hash begins AHash; -1 when it is not
      shown. }
    function RowOfHash(const AHash: string): Int;
    function Loaded(): Int;
    { The row's graph; nil while filtered, or without one. }
    function GraphAt(ARow: Int): TGraphRow;
  end;

  { A changed file's row: its path in the repository. }
  TFilePath = class
  public
    Path: string;
  end;

  TGitLogPanel = class(TVBox)
  private
    FFilter: TEdit;
    FNote: TLabel;
    FList: TCommitList;
    FDetails: TLabel;
    FFiles: TTreeView;
    FFilesOf: string;
    FHasCommits: Boolean;
    FPath: string;
    FPathBar: THBox;
    FPathLabel: TLabel;
    procedure SelectionChanged();
    procedure ShowDetails(C: TCommit);
  public
    { The selected commit changed (nil: none). }
    CommitSelected: TSignal<TCommit>;
    { A changed file was activated: its path in the repository. }
    FileActivated: TSignal<string>;
    RefreshRequested: TNotifySignal;
    { Show All, under a path's history: the whole log is wanted. }
    PathCleared: TNotifySignal;
    constructor Create(AParent: TWidget);
    procedure ReleaseHandlers(); override;
    { The commits of the log, or of the history of Path(). }
    procedure SetCommits(ACommits: TList<TCommit>);
    { The history of ARelPath (a path in the repository) is shown, '' the
      whole log: a bar over the list says whose, with Show All. }
    procedure SetPath(const ARelPath: string);
    function Path(): string;
    { A line over the list (loading, git's error); '' hides it. }
    procedure ShowNote(const AText: string);
    function Note(): string;
    { Select the commit whose hash begins AHash, clearing the filter when
      it hides it; False when it is not loaded. }
    function SelectCommit(const AHash: string): Boolean;
    function Selected(): TCommit;
    procedure SetFilter(const AText: string);
    { The files AHash changed, when it is still the commit selected. }
    procedure ShowFiles(const AHash: string; AFiles: TList<TCommitFile>);
    { Whether commits were given (SetCommits), even none. }
    property HasCommits: Boolean read FHasCommits;
    property List: TCommitList read FList;
    property Files: TTreeView read FFiles;
    property Details: TLabel read FDetails;
    property FilterEdit: TEdit read FFilter;
  end;

{ The newest AMax commits; never raises. }
function ReadLog(ARepo: TGitRepository; AMax: Int): TLogResult;
{ The newest AMax commits that changed ARelPath, followed through renames
  when AFollow; never raises. }
function ReadFileLog(ARepo: TGitRepository; const ARelPath: string; AFollow: Boolean; AMax: Int): TLogResult;
{ The files AC changed against its first parent; never raises. }
function ReadCommitFiles(ARepo: TGitRepository; AC: TCommit): TFilesResult;
{ A graph lane's colour. }
function LaneColor(AIndex: Int; ADark: Boolean): TColor;
{ A ref's label as shown ('HEAD -> main' is 'main', 'tag: v1' is 'v1'). }
function RefLabel(const ARef: string): string;

implementation

uses
  StrUtils, hx.ui.vcs, hx.vcs.status;

const
  LaneWidth = 14;
  GraphLeft = 6;
  DateWidth = 130;
  AuthorWidth = 150;
  Palette: array[0..7] of string = ('#3574f0', '#e08855', '#4fa35a', '#c94f9c', '#8a6ad6', '#2fa3a3', '#d24f4f', '#a39a2a');
  DarkPalette: array[0..7] of string = ('#6f9fff', '#f0a070', '#73bd79', '#e07ab8', '#a990f0', '#5cc8c8', '#f07070', '#c8be4a');

function ReadLog(ARepo: TGitRepository; AMax: Int): TLogResult;
begin
  Result := TLogResult.Create();
  try
    Result.Commits := ARepo.Log(AMax);
  except
    on E: Exception do
      Result.Error := E.Message;
  end;
end;

function ReadFileLog(ARepo: TGitRepository; const ARelPath: string; AFollow: Boolean; AMax: Int): TLogResult;
begin
  Result := TLogResult.Create();
  Result.Path := ARelPath;
  try
    Result.Commits := ARepo.FileLog(ARelPath, AFollow, AMax);
  except
    on E: Exception do
      Result.Error := E.Message;
  end;
end;

function ReadCommitFiles(ARepo: TGitRepository; AC: TCommit): TFilesResult;
var
  Parent: string;
begin
  Result := TFilesResult.Create();
  Result.Hash := AC.Hash;
  Parent := '';
  if AC.Parents.Count > 0 then
    Parent := AC.Parents[0];
  try
    Result.Files := ARepo.CommitFiles(AC.Hash, Parent);
  except
    on E: Exception do
      Result.Error := E.Message;
  end;
end;

function LaneColor(AIndex: Int; ADark: Boolean): TColor;
begin
  if ADark then
    Result := TColor.FromHex(DarkPalette[AIndex mod 8])
  else
    Result := TColor.FromHex(Palette[AIndex mod 8]);
end;

function RefLabel(const ARef: string): string;
begin
  Result := ARef;
  if StartsStr('HEAD -> ', Result) then
    Result := Copy(Result, 8, Length(Result) - 8)
  else if StartsStr('tag: ', Result) then
    Result := Copy(Result, 5, Length(Result) - 5);
end;

constructor TCommitList.Create(AParent: TWidget);
begin
  inherited Create(AParent);
  FAll := TList<TCommit>.Create();
  FGraph := TList<TGraphRow>.Create();
  FShown := TList<Int>.Create();
  AccessibleName := 'Commits';
end;

procedure TCommitList.SetCommits(ACommits: TList<TCommit>; AGraph: Boolean = True);
begin
  FAll := ACommits;
  FNoGraph := not AGraph;
  if AGraph then
    FGraph := LayoutGraph(ACommits)
  else
    FGraph := nil;
  Filter('');
end;

procedure TCommitList.Filter(const AFilter: string);
var
  I: Int;
begin
  FShown := TList<Int>.Create();
  FFiltered := Trim(AFilter) <> '';
  for I := 0 to FAll.Count - 1 do
    if FAll[I].Matches(AFilter) then
      FShown.Add(I);
  Self.Selection.Clear();
  ScrollToRow(0);
  Invalidate();
end;

function TCommitList.Loaded(): Int;
begin
  Result := FAll.Count;
end;

function TCommitList.RowCount(): Int;
begin
  Result := FShown.Count;
end;

function TCommitList.CommitAt(ARow: Int): TCommit;
begin
  if (ARow < 0) or (ARow >= FShown.Count) then
    Exit(nil);
  Result := FAll[FShown[ARow]];
end;

function TCommitList.GraphAt(ARow: Int): TGraphRow;
begin
  if FFiltered or FNoGraph or (ARow < 0) or (ARow >= FShown.Count) then
    Exit(nil);
  Result := FGraph[FShown[ARow]];
end;

function TCommitList.RowOfHash(const AHash: string): Int;
var
  I: Int;
begin
  if AHash = '' then
    Exit(-1);
  for I := 0 to FShown.Count - 1 do
    if StartsStr(AHash, FAll[FShown[I]].Hash) then
      Exit(I);
  Result := -1;
end;

function TCommitList.RowText(ARow: Int): string;
var
  C: TCommit;
begin
  C := CommitAt(ARow);
  if C = nil then
    Result := ''
  else
    Result := C.Subject;
end;

function LaneX(const R: TRectF; ALane: Int): Float32;
begin
  Result := R.Left + GraphLeft + ALane * LaneWidth + LaneWidth / 2;
end;

procedure TCommitList.PaintGraph(ACanvas: ICanvas; G: TGraphRow; const R: TRectF);
var
  E: TGraphEdge;
  Mid: Float32;
  Dark: Boolean;
  Pen: TStrokeStyle;
  NodeX: Float32;
begin
  Dark := Theme().Dark;
  Mid := R.Top + R.Height / 2;
  Pen := StrokeStyle(1.5, lcRound, ljRound);
  for E in G.Top do
    ACanvas.DrawLine(PointF(LaneX(R, E.FromLane), R.Top), PointF(LaneX(R, E.ToLane), Mid),
      PaintSolid(LaneColor(E.Color, Dark)), Pen);
  for E in G.Bottom do
    ACanvas.DrawLine(PointF(LaneX(R, E.FromLane), Mid), PointF(LaneX(R, E.ToLane), R.Bottom()),
      PaintSolid(LaneColor(E.Color, Dark)), Pen);
  NodeX := LaneX(R, G.Lane);
  ACanvas.FillEllipse(RectF(NodeX - 4, Mid - 4, 8, 8), PaintSolid(LaneColor(G.Color, Dark)));
end;

{ The refs as labels from X; the x after them. }
function TCommitList.PaintRefs(ACanvas: ICanvas; C: TCommit; X: Float32; const R: TRectF): Float32;
var
  Ref: string;
  L: TTextLine;
  Box: TRectF;
  Tint: TColor;
  Dark: Boolean;
begin
  Dark := Theme().Dark;
  for Ref in C.Refs do
  begin
    if StartsStr('tag: ', Ref) then
      Tint := VcsStateColor(vfsIgnored, Dark)
    else if StartsStr('HEAD', Ref) then
      Tint := VcsStateColor(vfsAdded, Dark)
    else if Pos('/', Ref) >= 0 then
      Tint := LaneColor(4, Dark)
    else
      Tint := VcsStateColor(vfsAdded, Dark);
    L := TTextLine.Create(Theme().Font(tsCaption), RefLabel(Ref));
    Box := RectF(X, R.Top + (R.Height - L.Height()) / 2 - 1, L.Width() + 8, L.Height() + 2);
    ACanvas.FillRoundRect(Box, TCornerRadii.Uniform(3), PaintSolid(Tint.WithAlpha(48)));
    L.DrawAt(ACanvas, PointF(X + 4, Box.Top + 1), PaintSolid(Tint));
    X := X + Box.Width + 4;
  end;
  Result := X;
end;

procedure TCommitList.PaintRow(ACanvas: ICanvas; ARow: Int; const R: TRectF; ASelected: Boolean);
var
  T: TTheme;
  C: TCommit;
  G: TGraphRow;
  X, Right, Y: Float32;
  L: TTextLine;
  Ink, Dim: TColor;
begin
  T := Theme();
  C := CommitAt(ARow);
  if C = nil then
    Exit;
  Ink := T.RowTextColor(ASelected, HasFocus());
  if ASelected and HasFocus() then
    Dim := Ink
  else
    Dim := T.Color(crTextSecondary);
  G := GraphAt(ARow);
  X := R.Left + 8;
  if G <> nil then
  begin
    PaintGraph(ACanvas, G, R);
    X := R.Left + GraphLeft + G.Width * LaneWidth + 6;
  end;
  Right := R.Right() - DateWidth - AuthorWidth;
  ACanvas.Save();
  ACanvas.ClipRect(RectF(R.Left, R.Top, MaxF(0, Right - 8 - R.Left), R.Height));
  X := PaintRefs(ACanvas, C, X, R);
  L := TTextLine.Create(T.Font(tsBody), C.Subject);
  Y := R.Top + (R.Height - L.Height()) / 2;
  L.DrawAt(ACanvas, PointF(X, Y), PaintSolid(Ink));
  ACanvas.Restore();
  ACanvas.Save();
  ACanvas.ClipRect(RectF(Right, R.Top, AuthorWidth - 8, R.Height));
  L := TTextLine.Create(T.Font(tsBody), C.AuthorName);
  L.DrawAt(ACanvas, PointF(Right, Y), PaintSolid(Dim));
  ACanvas.Restore();
  L := TTextLine.Create(T.Font(tsBody), FormatDateTime(C.AuthorTime, C.AuthorTz));
  L.DrawAt(ACanvas, PointF(Right + AuthorWidth, Y), PaintSolid(Dim));
end;

constructor TGitLogPanel.Create(AParent: TWidget);
var
  Bar: THBox;
  Refresh, ShowAll: TToolButton;
  Split, Right: TSplitter;
  FilesBox: TVBox;
  Scroll: TScrollArea;
  Head: TLabel;
begin
  inherited Create(AParent);
  CommitSelected := TSignal<TCommit>.Create();
  FileActivated := TSignal<string>.Create();
  RefreshRequested := TNotifySignal.Create();
  PathCleared := TNotifySignal.Create();
  FPathBar := THBox.Create(Self);
  FPathBar.Spacing := 4;
  FPathBar.Visible := False;
  FPathLabel := TLabel.Create(FPathBar, '');
  FPathLabel.Layout.Stretch := 1;
  FPathLabel.Layout.HAlign := alStart;
  ShowAll := TToolButton.Create(FPathBar, 'Show All');
  ShowAll.Tooltip := 'The whole log';
  ShowAll.Clicked.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.PathCleared.Emit();
    end);
  Bar := THBox.Create(Self);
  Bar.Spacing := 4;
  FFilter := TEdit.Create(Bar);
  FFilter.Placeholder := 'Text or hash';
  FFilter.AccessibleName := 'Filter commits';
  FFilter.Layout.Stretch := 1;
  FFilter.TextChanged.Connect(procedure [Weak Self] (AText: string)
    begin
      if Self <> nil then
        Self.FList.Filter(AText);
    end);
  Refresh := TToolButton.Create(Bar, 'Refresh');
  Refresh.Tooltip := 'Refresh the log';
  Refresh.Clicked.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.RefreshRequested.Emit();
    end);
  FNote := TLabel.Create(Self, '');
  FNote.ColorRole := crTextSecondary;
  FNote.Layout.HAlign := alStart;
  FNote.Visible := False;
  Split := TSplitter.Create(Self, orHorizontal);
  Split.AccessibleName := 'Log divider';
  Split.Layout.Stretch := 1;
  Split.KeepSecondPaneSize := True;
  Split.Position := 640;
  FList := TCommitList.Create(Split);
  FList.Selection.Changed.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.SelectionChanged();
    end);
  { The files above, the message and the rest below (scrolling), as
    IntelliJ IDEA has them. }
  Right := TSplitter.Create(Split, orVertical);
  Right.AccessibleName := 'Commit details divider';
  Right.Position := 110;
  Right.MinPaneSize := 48;
  FilesBox := TVBox.Create(Right);
  FilesBox.Spacing := 2;
  Head := TLabel.Create(FilesBox, 'Changed files');
  Head.TextStyle := tsBodyStrong;
  Head.Layout.HAlign := alStart;
  FFiles := TTreeView.Create(FilesBox);
  FFiles.AccessibleName := 'Changed files';
  FFiles.Layout.Stretch := 1;
  Scroll := TScrollArea.Create(Right);
  FDetails := TLabel.Create(nil, '');
  FDetails.WordWrap := True;
  FDetails.Layout.HAlign := alStretch;
  Scroll.SetContent(FDetails);
  FFiles.Activated.Connect(procedure [Weak Self] (ARow: Int)
    var
      Item: TTreeItem;
    begin
      if Self = nil then
        Exit;
      Item := Self.FFiles.ItemAt(ARow);
      if (Item <> nil) and (Item.Data <> nil) then
        Self.FileActivated.Emit(TFilePath(Item.Data).Path);
    end);
end;

procedure TGitLogPanel.ReleaseHandlers();
begin
  inherited ReleaseHandlers();
  if CommitSelected <> nil then
    CommitSelected.DisconnectAll();
  if FileActivated <> nil then
    FileActivated.DisconnectAll();
  if RefreshRequested <> nil then
    RefreshRequested.DisconnectAll();
  if PathCleared <> nil then
    PathCleared.DisconnectAll();
end;

procedure TGitLogPanel.SetCommits(ACommits: TList<TCommit>);
var
  Keep: string;
begin
  Keep := '';
  if Selected() <> nil then
    Keep := Selected().Hash;
  FHasCommits := True;
  FList.SetCommits(ACommits, FPath = '');
  if FFilter.Text <> '' then
    FList.Filter(FFilter.Text);
  if ACommits.Count = 0 then
    ShowNote('No commits')
  else
    ShowNote('');
  if Keep <> '' then
    SelectCommit(Keep)
  else
    SelectionChanged();
end;

procedure TGitLogPanel.SetPath(const ARelPath: string);
begin
  FPath := ARelPath;
  FPathLabel.Text := 'History of ' + ARelPath;
  FPathBar.Visible := ARelPath <> '';
end;

function TGitLogPanel.Path(): string;
begin
  Result := FPath;
end;

procedure TGitLogPanel.ShowNote(const AText: string);
begin
  FNote.Text := AText;
  FNote.Visible := AText <> '';
end;

function TGitLogPanel.Note(): string;
begin
  Result := FNote.Text;
end;

procedure TGitLogPanel.SetFilter(const AText: string);
begin
  FFilter.Text := AText;
  FList.Filter(AText);
end;

function TGitLogPanel.SelectCommit(const AHash: string): Boolean;
var
  Row: Int;
begin
  Row := FList.RowOfHash(AHash);
  if (Row < 0) and (FFilter.Text <> '') then
  begin
    SetFilter('');
    Row := FList.RowOfHash(AHash);
  end;
  Result := Row >= 0;
  if Result then
  begin
    FList.SelectRow(Row);
    FList.ScrollToRow(Row);
  end;
end;

function TGitLogPanel.Selected(): TCommit;
begin
  if FList.Selection.SelectedCount() = 0 then
    Exit(nil);
  Result := FList.CommitAt(FList.Selection.Selected(0));
end;

procedure TGitLogPanel.SelectionChanged();
var
  C: TCommit;
begin
  C := Selected();
  ShowDetails(C);
  CommitSelected.Emit(C);
end;

procedure TGitLogPanel.ShowDetails(C: TCommit);
var
  Text, Ref: string;
begin
  FFiles.ClearRoots();
  FFiles.ItemsChanged();
  FFilesOf := '';
  if C = nil then
  begin
    FDetails.Text := '';
    Exit;
  end;
  FFilesOf := C.Hash;
  Text := C.Message() + #10 + #10 + C.Hash + #10 + C.AuthorName;
  if C.AuthorMail <> '' then
    Text := Text + ' <' + C.AuthorMail + '>';
  Text := Text + ', ' + FormatDateTime(C.AuthorTime, C.AuthorTz);
  if C.CommitterName <> C.AuthorName then
    Text := Text + #10 + 'Committed by ' + C.CommitterName + ', ' + FormatDateTime(C.CommitTime, C.CommitTz);
  if C.Refs.Count > 0 then
  begin
    Text := Text + #10;
    for Ref in C.Refs do
      Text := Text + #10 + RefLabel(Ref);
  end;
  FDetails.Text := Text;
end;

procedure TGitLogPanel.ShowFiles(const AHash: string; AFiles: TList<TCommitFile>);
var
  F: TCommitFile;
  Item: TTreeItem;
  State: TVcsFileState;
  P: TFilePath;
begin
  if AHash <> FFilesOf then
    Exit;
  FFiles.ClearRoots();
  for F in AFiles do
  begin
    if F.Kind = cfRenamed then
      Item := FFiles.AddRoot(F.Path + ' (from ' + F.OldPath + ')')
    else
      Item := FFiles.AddRoot(F.Path);
    case F.Kind of
      cfAdded, cfCopied: State := vfsAdded;
      cfDeleted: State := vfsDeleted;
      cfRenamed: State := vfsRenamed;
    else
      State := vfsModified;
    end;
    Item.TextColor := VcsStateColor(State, Theme().Dark);
    P := TFilePath.Create();
    P.Path := F.Path;
    Item.Data := P;
  end;
  FFiles.ItemsChanged();
end;

end.
