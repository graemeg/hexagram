{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The editor area: one closable tab per open file (docs/plan.adoc, Phase
  1).  A modified file shows '*' in its tab; closing it asks first.
  Library sources open read-only under a banner naming the artefact.
  Unsaved text is offered to Find in Files through OverlayText.

  A picture (IsImagePath) opens in an image viewer in place of an editor.
  A tab's index is the same whatever it shows; Doc and Active are nil for
  a picture's tab (TabPath and ActiveImage name it), so everything that
  works on text passes it by. }

unit hx.ui.editors;

interface

uses
  Generics.Collections,
  bui.core.signals, bui.toolkit.widget, bui.toolkit.layouts,
  bui.widgets.basic, bui.widgets.containers, bui.widgets.codeedit,
  bui.widgets.dialogs,
  hx.core.files, hx.ui.findbar, hx.ui.diskwatch, hx.ui.banner, hx.ui.imageviewer, hx.ui.diffviewer;

type
  TEditorDoc = class
  public
    Path: string;
    Editor: TCodeEditor;
    FindBar: TFindBar;
    Page: TVBox;
    ReadOnly: Boolean;
    Modified: Boolean;
    { The file is gone from the disk (the text stays until saved). }
    Deleted: Boolean;
    { The text last read from or written to the disk, or the disk's text
      the user kept the editor's over: a change event finding the disk
      still so is no change (a touch, an NFS attribute refresh). }
    DiskText: string;
    function Name(): string;
  end;

  { Whether a path is read-only, and what it belongs to (the artefact and
    version), for the banner shown when it is. }
  TReadOnlyQuery = reference to function(const APath: string; out ABanner: string): Boolean;
  { A press in an editor's gutter (where breakpoints go). }
  TGutterHandler = reference to procedure(const APath: string; ALine: Int);

  TEditorArea = class(TVBox)
  private
    FTabs: TTabControl;
    { One a tab: a TEditorDoc, a TImageViewer or a TDiffViewer. }
    FPages: TList<TObject>;
    FFs: IFileSystem;
    FReadOnly: TReadOnlyQuery;
    FOnGutter: TGutterHandler;
    FOnChangeMark: TGutterHandler;
    FOnAnnotationClicked: TGutterHandler;
    FOnAnnotationHovered: TGutterHandler;
    FRecent: TList<string>;
    FDiskWatch: TDiskWatch;
    FDiskDialog: TDialog;
    procedure SetDiskWatch(AValue: TDiskWatch);
    procedure ChangedOnDisk(const AEvent: TFileEvent);
    procedure Reload(ADoc: TEditorDoc; const AText: string);
    procedure AskToReload(ADoc: TEditorDoc; const ADiskText: string);
    function IndexOfPath(const APath: string): Int;
    procedure UpdateTitle(ADoc: TEditorDoc);
    procedure DocChanged(ADoc: TEditorDoc);
    procedure NoteRecent(const APath: string);
    function OpenImage(const APath: string): Boolean;
    procedure ReloadImage(AViewer: TImageViewer);
  public
    { The active editor changed (another tab, or none). }
    ActiveChanged: TNotifySignal;
    { The active editor's caret moved. }
    CaretMoved: TNotifySignal;
    { An editor's view moved (its path). }
    Scrolled: TSignal<string>;
    { A file was saved (its path). }
    Saved: TSignal<string>;
    { An editor's text changed (its path), by typing or a reload. }
    Edited: TSignal<string>;
    { A file was opened in a new editor (its path). }
    Opened: TSignal<string>;
    { An editor's text is about to be replaced by the file's, changed
      outside the IDE (its path); then it was. }
    Reloading: TSignal<string>;
    Reloaded: TSignal<string>;
    constructor Create(AParent: TWidget; AFs: IFileSystem; AReadOnly: TReadOnlyQuery);
    { Open APath (or switch to it) with the caret at ALine, ACol (0-based;
      -1 keeps the current position).  False when it cannot be read. }
    function Open(const APath: string; ALine: Int = -1; ACol: Int = 0): Boolean;
    { The current tab's editor; nil when there is none or it shows a
      picture. }
    function Active(): TEditorDoc;
    { The current tab's image viewer, or nil. }
    function ActiveImage(): TImageViewer;
    { The current tab's comparison, or nil. }
    function ActiveDiff(): TDiffViewer;
    { The diff on tab AIndex; nil when that tab is not a diff. }
    function DiffAt(AIndex: Int): TDiffViewer;
    { Show AOldText beside ANewText (versions of APath) in a tab titled
      ATitle, the one already showing AKey's comparison or a new one. }
    function OpenDiff(const AKey, ATitle, APath, AOldTitle, AOldText, ANewTitle, ANewText: string): TDiffViewer;
    function ActiveIndex(): Int;
    function TabCount(): Int;
    { The file tab AIndex shows; '' for a comparison's tab. }
    function TabPath(AIndex: Int): string;
    { Tab AIndex's editor; nil for a picture's tab. }
    function Doc(AIndex: Int): TEditorDoc;
    function Save(ADoc: TEditorDoc): Boolean;
    procedure SaveAll();
    { Show the disk's text of APath in its editor, if it is open, dropping
      unsaved changes (Local History keeps them); after git wrote the
      file (a rollback). }
    procedure ReloadFromDisk(const APath: string);
    { Close tab AIndex; a modified file asks (Save, Don't Save, Cancel). }
    procedure CloseDoc(AIndex: Int);
    { Close without asking. }
    procedure Discard(AIndex: Int);
    procedure NextTab();
    procedure PreviousTab();
    { Unsaved text of APath, for searches. }
    function OverlayText(const APath: string; out AText: string): Boolean;
    { Most recently used first. }
    function RecentFiles(): TList<string>;
    { Find the open editor of APath, or nil (a picture's too). }
    function DocOf(const APath: string): TEditorDoc;
    property Tabs: TTabControl read FTabs;
    property OnGutter: TGutterHandler read FOnGutter write FOnGutter;
    { A press on a change mark (its index, in place of a line). }
    property OnChangeMark: TGutterHandler read FOnChangeMark write FOnChangeMark;
    { A press on a line's annotation (Annotate with Git Blame). }
    property OnAnnotationClicked: TGutterHandler read FOnAnnotationClicked write FOnAnnotationClicked;
    { The pointer moved onto a line's annotation, or off them (-1). }
    property OnAnnotationHovered: TGutterHandler read FOnAnnotationHovered write FOnAnnotationHovered;
    { Watches open files for changes made outside the IDE: an unedited
      editor reloads, an edited one asks (docs/progress.adoc). }
    property DiskWatch: TDiskWatch read FDiskWatch write SetDiskWatch;
    { The open "file changed on disk" question, or nil. }
    function DiskDialog(): TDialog;
  end;

implementation

uses
  SysUtils, bui.core.bytes, bui.toolkit.types, hx.core.paths, hx.core.diskchange, hx.ui.highlighters;

function TEditorDoc.Name(): string;
begin
  Result := BaseName(Path);
end;

constructor TEditorArea.Create(AParent: TWidget; AFs: IFileSystem; AReadOnly: TReadOnlyQuery);
begin
  inherited Create(AParent);
  FFs := AFs;
  FReadOnly := AReadOnly;
  FPages := TList<TObject>.Create();
  FRecent := TList<string>.Create();
  ActiveChanged := TNotifySignal.Create();
  CaretMoved := TNotifySignal.Create();
  Scrolled := TSignal<string>.Create();
  Saved := TSignal<string>.Create();
  Edited := TSignal<string>.Create();
  Opened := TSignal<string>.Create();
  Reloading := TSignal<string>.Create();
  Reloaded := TSignal<string>.Create();
  Layout.Stretch := 1;
  FTabs := TTabControl.Create(Self);
  FTabs.Closable := True;
  FTabs.Layout.Stretch := 1;
  FTabs.CloseRequested.Connect(procedure [Weak Self] (AIndex: Int)
    begin
      if Self <> nil then
        Self.CloseDoc(AIndex);
    end);
  FTabs.CurrentChanged.Connect(procedure [Weak Self] (AIndex: Int)
    begin
      if Self = nil then
        Exit;
      if (AIndex >= 0) and (AIndex < Self.FPages.Count) then
        Self.NoteRecent(Self.TabPath(AIndex));
      Self.ActiveChanged.Emit();
    end);
end;

function TEditorArea.IndexOfPath(const APath: string): Int;
var
  I: Int;
begin
  for I := 0 to FPages.Count - 1 do
    if TabPath(I) = APath then
      Exit(I);
  Result := -1;
end;

procedure TEditorArea.NoteRecent(const APath: string);
var
  I: Int;
begin
  I := FRecent.IndexOf(APath);
  if I >= 0 then
    FRecent.Delete(I);
  FRecent.Insert(0, APath);
  while FRecent.Count > 50 do
    FRecent.Delete(FRecent.Count - 1);
end;

procedure TEditorArea.UpdateTitle(ADoc: TEditorDoc);
var
  I: Int;
  T: string;
begin
  I := FPages.IndexOf(ADoc);
  if I < 0 then
    Exit;
  T := ADoc.Name();
  if ADoc.Modified then
    T := '*' + T;
  if ADoc.Deleted then
    T := T + ' (deleted)';
  FTabs.SetTitle(I, T);
end;

procedure TEditorArea.DocChanged(ADoc: TEditorDoc);
begin
  Edited.Emit(ADoc.Path);
  if not ADoc.Modified then
  begin
    ADoc.Modified := True;
    UpdateTitle(ADoc);
  end;
end;

function TEditorArea.Open(const APath: string; ALine: Int = -1; ACol: Int = 0): Boolean;
var
  I: Int;
  D: TEditorDoc;
  Text, Banner: string;
  B: TReadOnlyBanner;
  [Weak] Doc: TEditorDoc;
begin
  I := IndexOfPath(APath);
  if (I >= 0) and not (FPages[I] is TEditorDoc) then
  begin
    FTabs.Current := I;
    Exit(True);
  end;
  if (I < 0) and IsImagePath(APath) then
    Exit(OpenImage(APath));
  if I >= 0 then
  begin
    FTabs.Current := I;
    D := TEditorDoc(FPages[I]);
  end
  else
  begin
    try
      Text := FFs.ReadText(APath);
    except
      on E: EFileError do
        Exit(False);
    end;
    D := TEditorDoc.Create();
    D.Path := APath;
    D.Page := TVBox.Create(nil);
    Banner := '';
    D.ReadOnly := (FReadOnly <> nil) and FReadOnly(APath, Banner);
    if D.ReadOnly then
    begin
      B := TReadOnlyBanner.Create(D.Page, 'Library source (read-only).', Banner + '  ' + APath);
    end;
    { The find bar sits between the banner and the text. }
    D.Editor := TCodeEditor.Create(nil);
    D.FindBar := TFindBar.Create(D.Page, D.Editor);
    D.Page.AddChild(D.Editor);
    D.Editor.Layout.Stretch := 1;
    D.Editor.AccessibleName := BaseName(APath);
    D.Editor.Highlighter := HighlighterFor(APath);
    D.Editor.Text := Text;
    D.DiskText := Text;
    D.Editor.ReadOnly := D.ReadOnly;
    Doc := D;
    D.Editor.TextChanged.Connect(procedure [Weak Self] ()
      begin
        if (Self <> nil) and (Doc <> nil) then
          Self.DocChanged(Doc);
      end);
    D.Editor.GutterClicked.Connect(procedure [Weak Self] (ALine: Int)
      begin
        if (Self <> nil) and (Doc <> nil) and (Self.FOnGutter <> nil) then
          Self.FOnGutter(Doc.Path, ALine);
      end);
    D.Editor.ChangeMarkClicked.Connect(procedure [Weak Self] (AIndex: Int)
      begin
        if (Self <> nil) and (Doc <> nil) and (Self.FOnChangeMark <> nil) then
          Self.FOnChangeMark(Doc.Path, AIndex);
      end);
    D.Editor.AnnotationClicked.Connect(procedure [Weak Self] (ALine: Int)
      begin
        if (Self <> nil) and (Doc <> nil) and (Self.FOnAnnotationClicked <> nil) then
          Self.FOnAnnotationClicked(Doc.Path, ALine);
      end);
    D.Editor.AnnotationHovered.Connect(procedure [Weak Self] (ALine: Int)
      begin
        if (Self <> nil) and (Doc <> nil) and (Self.FOnAnnotationHovered <> nil) then
          Self.FOnAnnotationHovered(Doc.Path, ALine);
      end);
    D.Editor.CaretMoved.Connect(procedure [Weak Self] ()
      begin
        if Self <> nil then
          Self.CaretMoved.Emit();
      end);
    D.Editor.Scrolled.Connect(procedure [Weak Self] ()
      begin
        if (Self <> nil) and (Doc <> nil) then
          Self.Scrolled.Emit(Doc.Path);
      end);
    FPages.Add(D);
    FTabs.AddTab(D.Name(), D.Page);
    if FDiskWatch <> nil then
      FDiskWatch.Watch(APath);
    FTabs.Current := FPages.Count - 1;
    NoteRecent(APath);
    Opened.Emit(APath);
    ActiveChanged.Emit();
  end;
  if ALine >= 0 then
  begin
    D.Editor.SetCaret(ALine, ACol);
    D.Editor.CentreCaret();
  end;
  if Window() <> nil then
    Window().FocusWidget(D.Editor, False);
  Result := True;
end;

{ A picture in a viewer of its own, its bytes read now. }
function TEditorArea.OpenImage(const APath: string): Boolean;
var
  V: TImageViewer;
  Data: string;
begin
  try
    Data := FFs.ReadText(APath);
  except
    on E: EFileError do
      Exit(False);
  end;
  V := TImageViewer.Create(nil, APath);
  V.Load(BytesOfString(Data));
  FPages.Add(V);
  FTabs.AddTab(BaseName(APath), V);
  if FDiskWatch <> nil then
    FDiskWatch.Watch(APath);
  FTabs.Current := FPages.Count - 1;
  NoteRecent(APath);
  Opened.Emit(APath);
  ActiveChanged.Emit();
  Result := True;
end;

{ Changed on disk: shown again; gone, it stays as it was. }
procedure TEditorArea.ReloadImage(AViewer: TImageViewer);
var
  Data: string;
begin
  if not FFs.Exists(AViewer.Path) then
    Exit;
  try
    Data := FFs.ReadText(AViewer.Path);
  except
    on E: EFileError do
      Exit;
  end;
  AViewer.Load(BytesOfString(Data));
end;

function TEditorArea.DocOf(const APath: string): TEditorDoc;
var
  I: Int;
begin
  I := IndexOfPath(APath);
  if I >= 0 then
    Result := Doc(I)
  else
    Result := nil;
end;

function TEditorArea.Active(): TEditorDoc;
var
  I: Int;
begin
  I := FTabs.Current;
  if (I < 0) or (I >= FPages.Count) then
    Exit(nil);
  Result := Doc(I);
end;

function TEditorArea.ActiveImage(): TImageViewer;
var
  I: Int;
begin
  I := FTabs.Current;
  if (I < 0) or (I >= FPages.Count) or not (FPages[I] is TImageViewer) then
    Exit(nil);
  Result := TImageViewer(FPages[I]);
end;

function TEditorArea.ActiveDiff(): TDiffViewer;
var
  I: Int;
begin
  I := FTabs.Current;
  if (I < 0) or (I >= FPages.Count) or not (FPages[I] is TDiffViewer) then
    Exit(nil);
  Result := TDiffViewer(FPages[I]);
end;

function TEditorArea.DiffAt(AIndex: Int): TDiffViewer;
begin
  Result := nil;
  if (AIndex >= 0) and (AIndex < FPages.Count) and (FPages[AIndex] is TDiffViewer) then
    Result := TDiffViewer(FPages[AIndex]);
end;

function TEditorArea.OpenDiff(const AKey, ATitle, APath, AOldTitle, AOldText, ANewTitle, ANewText: string): TDiffViewer;
var
  I: Int;
begin
  Result := nil;
  for I := 0 to FPages.Count - 1 do
    if (FPages[I] is TDiffViewer) and (TDiffViewer(FPages[I]).Key = AKey) then
    begin
      Result := TDiffViewer(FPages[I]);
      FTabs.Current := I;
      Break;
    end;
  if Result = nil then
  begin
    Result := TDiffViewer.Create(nil, AKey);
    FPages.Add(Result);
    FTabs.AddTab(ATitle, Result);
    FTabs.Current := FPages.Count - 1;
  end;
  Result.ShowTexts(APath, AOldTitle, AOldText, ANewTitle, ANewText);
  ActiveChanged.Emit();
  if Window() <> nil then
    Window().FocusWidget(Result.View.Right, False);
end;

function TEditorArea.ActiveIndex(): Int;
begin
  Result := FTabs.Current;
end;

function TEditorArea.TabCount(): Int;
begin
  Result := FPages.Count;
end;

function TEditorArea.TabPath(AIndex: Int): string;
begin
  if FPages[AIndex] is TEditorDoc then
    Result := TEditorDoc(FPages[AIndex]).Path
  else if FPages[AIndex] is TImageViewer then
    Result := TImageViewer(FPages[AIndex]).Path
  else
    Result := '';
end;

function TEditorArea.Doc(AIndex: Int): TEditorDoc;
begin
  if FPages[AIndex] is TEditorDoc then
    Result := TEditorDoc(FPages[AIndex])
  else
    Result := nil;
end;

function TEditorArea.Save(ADoc: TEditorDoc): Boolean;
begin
  Result := False;
  if (ADoc = nil) or ADoc.ReadOnly then
    Exit;
  try
    FFs.WriteText(ADoc.Path, ADoc.Editor.Text);
  except
    on E: EFileError do
      Exit;
  end;
  ADoc.Modified := False;
  ADoc.DiskText := ADoc.Editor.Text;
  if ADoc.Deleted then
  begin
    ADoc.Deleted := False;
    if FDiskWatch <> nil then
      FDiskWatch.Rewatch(ADoc.Path);
  end;
  UpdateTitle(ADoc);
  Saved.Emit(ADoc.Path);
  Result := True;
end;

procedure TEditorArea.SaveAll();
var
  I: Int;
begin
  for I := 0 to FPages.Count - 1 do
    if (Doc(I) <> nil) and Doc(I).Modified then
      Save(Doc(I));
end;

procedure TEditorArea.ReloadFromDisk(const APath: string);
var
  D: TEditorDoc;
  Text: string;
begin
  D := DocOf(APath);
  if (D = nil) or not FFs.Exists(APath) then
    Exit;
  try
    Text := FFs.ReadText(APath);
  except
    on E: EFileError do
      Exit;
  end;
  if (Text <> D.Editor.Text) or D.Modified then
    Reload(D, Text);
end;

procedure TEditorArea.Discard(AIndex: Int);
begin
  if (AIndex < 0) or (AIndex >= FPages.Count) then
    Exit;
  if FDiskWatch <> nil then
    FDiskWatch.Unwatch(TabPath(AIndex));
  FPages.Delete(AIndex);
  FTabs.RemoveTab(AIndex);
  ActiveChanged.Emit();
end;

procedure TEditorArea.CloseDoc(AIndex: Int);
var
  D: TEditorDoc;
begin
  if (AIndex < 0) or (AIndex >= FPages.Count) then
    Exit;
  D := Doc(AIndex);
  if (D = nil) or not D.Modified or (Window() = nil) then
  begin
    Discard(AIndex);
    Exit;
  end;
  ShowMessage(Window(), 'Save changes', 'Save the changes to ' + D.Name() + ' before closing?',
    [dbYes, dbNo, dbCancel],
    procedure [Weak Self] (AResult: TDialogResult)
    var
      I: Int;
    begin
      if Self = nil then
        Exit;
      I := Self.FPages.IndexOf(D);
      if I < 0 then
        Exit;
      if (AResult = drYes) and Self.Save(D) then
        Self.Discard(I)
      else if AResult = drNo then
        Self.Discard(I);
    end);
end;

procedure TEditorArea.SetDiskWatch(AValue: TDiskWatch);
var
  I: Int;
begin
  FDiskWatch := AValue;
  if FDiskWatch = nil then
    Exit;
  FDiskWatch.Changed.Connect(procedure [Weak Self] (E: TFileEvent)
    begin
      if Self <> nil then
        Self.ChangedOnDisk(E);
    end);
  for I := 0 to FPages.Count - 1 do
    FDiskWatch.Watch(TabPath(I));
end;

function TEditorArea.DiskDialog(): TDialog;
begin
  Result := FDiskDialog;
end;

procedure TEditorArea.ChangedOnDisk(const AEvent: TFileEvent);
var
  D: TEditorDoc;
  I: Int;
  Exists: Boolean;
  Disk: string;
begin
  I := IndexOfPath(AEvent.Path);
  if (I >= 0) and (FPages[I] is TImageViewer) then
  begin
    ReloadImage(TImageViewer(FPages[I]));
    Exit;
  end;
  D := DocOf(AEvent.Path);
  if D = nil then
    Exit;
  Exists := FFs.Exists(AEvent.Path);
  Disk := '';
  if Exists then
  begin
    { Deleted, yet there: renamed over (an atomic save); TDiskWatch has
      watched the new file. }
    try
      Disk := FFs.ReadText(AEvent.Path);
    except
      on E: EFileError do
        Exit;
    end;
  end;
  case DiskChangeAction(Exists, D.Modified, D.Editor.Text, D.DiskText, Disk) of
    daNone:
      begin
        { The disk holds the editor's text (the IDE's own save): nothing
          is unsaved.  Else the disk is as it was: the edits stay. }
        if D.Editor.Text = Disk then
        begin
          D.Modified := False;
          D.DiskText := Disk;
        end;
        D.Deleted := False;
        UpdateTitle(D);
      end;
    daReload: Reload(D, Disk);
    daAsk: AskToReload(D, Disk);
    daDeleted:
      begin
        D.Deleted := True;
        UpdateTitle(D);
      end;
  end;
end;

{ Replace the editor's text with the disk's, keeping the caret where it
  was as far as the new text allows. }
procedure TEditorArea.Reload(ADoc: TEditorDoc; const AText: string);
var
  Line, Col: Int;
begin
  Reloading.Emit(ADoc.Path);
  Line := ADoc.Editor.Caret.Line;
  Col := ADoc.Editor.Caret.Col;
  ADoc.Editor.Text := AText;
  if Line >= ADoc.Editor.LineCount() then
    Line := ADoc.Editor.LineCount() - 1;
  if Col > Length(ADoc.Editor.Line(Line)) then
    Col := Length(ADoc.Editor.Line(Line));
  ADoc.Editor.SetCaret(Line, Col);
  ADoc.Modified := False;
  ADoc.DiskText := AText;
  ADoc.Deleted := False;
  UpdateTitle(ADoc);
  Reloaded.Emit(ADoc.Path);
end;

procedure TEditorArea.AskToReload(ADoc: TEditorDoc; const ADiskText: string);
var
  Dlg: TDialog;
  L: TLabel;
begin
  if (FDiskDialog <> nil) or (Window() = nil) then
    Exit;
  Dlg := TDialog.Create('File Changed on Disk');
  L := TLabel.Create(Dlg.Content(), ADoc.Name() + ' has changed on disk (' +
    ChangeSummary(ADoc.Editor.Text, ADiskText) + '),' + #10 + 'and the editor has unsaved changes.');
  L.Layout.HAlign := alStart;
  Dlg.AddButton('Keep Memory Changes', drNo);
  Dlg.AddButton('Load File System Changes', drYes, True);
  Dlg.OnResult := procedure [Weak Self] (AResult: TDialogResult)
    var
      Text: string;
    begin
      if Self = nil then
        Exit;
      Self.FDiskDialog := nil;
      if Self.FPages.IndexOf(ADoc) < 0 then
        Exit;
      { Keep Memory Changes: this disk text is answered for. }
      if AResult <> drYes then
      begin
        ADoc.DiskText := ADiskText;
        Exit;
      end;
      try
        Text := Self.FFs.ReadText(ADoc.Path);
      except
        on E: EFileError do
          Exit;
      end;
      Self.Reload(ADoc, Text);
    end;
  FDiskDialog := Dlg;
  Dlg.ShowIn(Window());
end;

procedure TEditorArea.NextTab();
begin
  if FPages.Count > 0 then
    FTabs.Current := (FTabs.Current + 1) mod FPages.Count;
end;

procedure TEditorArea.PreviousTab();
begin
  if FPages.Count > 0 then
    FTabs.Current := (FTabs.Current + FPages.Count - 1) mod FPages.Count;
end;

function TEditorArea.OverlayText(const APath: string; out AText: string): Boolean;
var
  I: Int;
begin
  I := IndexOfPath(APath);
  Result := (I >= 0) and (Doc(I) <> nil) and Doc(I).Modified;
  if Result then
    AText := Doc(I).Editor.Text;
end;

function TEditorArea.RecentFiles(): TList<string>;
var
  I: Int;
begin
  Result := TList<string>.Create();
  for I := 0 to FRecent.Count - 1 do
    Result.Add(FRecent[I]);
end;

end.
