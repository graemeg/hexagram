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
  Unsaved text is offered to Find in Files through OverlayText. }

unit hx.ui.editors;

interface

uses
  Generics.Collections,
  cui.core.signals, cui.toolkit.widget, cui.toolkit.layouts,
  cui.widgets.basic, cui.widgets.containers, cui.widgets.codeedit,
  hx.core.files, hx.ui.findbar;

type
  TEditorDoc = class
  public
    Path: string;
    Editor: TCodeEditor;
    FindBar: TFindBar;
    Page: TVBox;
    ReadOnly: Boolean;
    Modified: Boolean;
    function Name(): string;
  end;

  { Whether a path is read-only, and the banner to show when it is. }
  TReadOnlyQuery = reference to function(const APath: string; out ABanner: string): Boolean;
  { A press in an editor's gutter (where breakpoints go). }
  TGutterHandler = reference to procedure(const APath: string; ALine: Int);

  TEditorArea = class(TVBox)
  private
    FTabs: TTabControl;
    FDocs: TList<TEditorDoc>;
    FFs: IFileSystem;
    FReadOnly: TReadOnlyQuery;
    FOnGutter: TGutterHandler;
    FRecent: TList<string>;
    function IndexOfPath(const APath: string): Int;
    procedure UpdateTitle(ADoc: TEditorDoc);
    procedure DocChanged(ADoc: TEditorDoc);
    procedure NoteRecent(const APath: string);
  public
    { The active editor changed (another tab, or none). }
    ActiveChanged: TNotifySignal;
    { The active editor's caret moved. }
    CaretMoved: TNotifySignal;
    { A file was saved (its path). }
    Saved: TSignal<string>;
    constructor Create(AParent: TWidget; AFs: IFileSystem; AReadOnly: TReadOnlyQuery);
    { Open APath (or switch to it) with the caret at ALine, ACol (0-based;
      -1 keeps the current position).  False when it cannot be read. }
    function Open(const APath: string; ALine: Int = -1; ACol: Int = 0): Boolean;
    function Active(): TEditorDoc;
    function ActiveIndex(): Int;
    function DocCount(): Int;
    function Doc(AIndex: Int): TEditorDoc;
    function Save(ADoc: TEditorDoc): Boolean;
    procedure SaveAll();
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
    { Find the open editor of APath, or nil. }
    function DocOf(const APath: string): TEditorDoc;
    property Tabs: TTabControl read FTabs;
    property OnGutter: TGutterHandler read FOnGutter write FOnGutter;
  end;

implementation

uses
  SysUtils, cui.toolkit.types, cui.widgets.dialogs, hx.core.paths, hx.core.text;

function TEditorDoc.Name(): string;
begin
  Result := BaseName(Path);
end;

function IsPascal(const APath: string): Boolean;
var
  L: string;
begin
  L := LowerCase(APath);
  Result := EndsWith(L, '.pas') or EndsWith(L, '.pp') or EndsWith(L, '.inc') or EndsWith(L, '.lpr') or
    EndsWith(L, '.dpr');
end;

constructor TEditorArea.Create(AParent: TWidget; AFs: IFileSystem; AReadOnly: TReadOnlyQuery);
begin
  inherited Create(AParent);
  FFs := AFs;
  FReadOnly := AReadOnly;
  FDocs := TList<TEditorDoc>.Create();
  FRecent := TList<string>.Create();
  ActiveChanged := TNotifySignal.Create();
  CaretMoved := TNotifySignal.Create();
  Saved := TSignal<string>.Create();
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
      if Self.Active() <> nil then
        Self.NoteRecent(Self.Active().Path);
      Self.ActiveChanged.Emit();
    end);
end;

function TEditorArea.IndexOfPath(const APath: string): Int;
var
  I: Int;
begin
  for I := 0 to FDocs.Count - 1 do
    if FDocs[I].Path = APath then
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
  I := FDocs.IndexOf(ADoc);
  if I < 0 then
    Exit;
  T := ADoc.Name();
  if ADoc.Modified then
    T := '*' + T;
  FTabs.SetTitle(I, T);
end;

procedure TEditorArea.DocChanged(ADoc: TEditorDoc);
begin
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
  B: TLabel;
  [Weak] Doc: TEditorDoc;
begin
  I := IndexOfPath(APath);
  if I >= 0 then
  begin
    FTabs.Current := I;
    D := FDocs[I];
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
      B := TLabel.Create(D.Page, Banner);
      B.ColorRole := crTextSecondary;
      B.Layout.HAlign := alStart;
    end;
    { The find bar sits between the banner and the text. }
    D.Editor := TCodeEditor.Create(nil);
    D.FindBar := TFindBar.Create(D.Page, D.Editor);
    D.Page.AddChild(D.Editor);
    D.Editor.Layout.Stretch := 1;
    D.Editor.AccessibleName := BaseName(APath);
    if IsPascal(APath) then
      D.Editor.Highlighter := TPascalHighlighter.Create();
    D.Editor.Text := Text;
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
    D.Editor.CaretMoved.Connect(procedure [Weak Self] ()
      begin
        if Self <> nil then
          Self.CaretMoved.Emit();
      end);
    FDocs.Add(D);
    FTabs.AddTab(D.Name(), D.Page);
    FTabs.Current := FDocs.Count - 1;
    NoteRecent(APath);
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

function TEditorArea.DocOf(const APath: string): TEditorDoc;
var
  I: Int;
begin
  I := IndexOfPath(APath);
  if I >= 0 then
    Result := FDocs[I]
  else
    Result := nil;
end;

function TEditorArea.Active(): TEditorDoc;
var
  I: Int;
begin
  I := FTabs.Current;
  if (I < 0) or (I >= FDocs.Count) then
    Exit(nil);
  Result := FDocs[I];
end;

function TEditorArea.ActiveIndex(): Int;
begin
  Result := FTabs.Current;
end;

function TEditorArea.DocCount(): Int;
begin
  Result := FDocs.Count;
end;

function TEditorArea.Doc(AIndex: Int): TEditorDoc;
begin
  Result := FDocs[AIndex];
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
  UpdateTitle(ADoc);
  Saved.Emit(ADoc.Path);
  Result := True;
end;

procedure TEditorArea.SaveAll();
var
  I: Int;
begin
  for I := 0 to FDocs.Count - 1 do
    if FDocs[I].Modified then
      Save(FDocs[I]);
end;

procedure TEditorArea.Discard(AIndex: Int);
begin
  if (AIndex < 0) or (AIndex >= FDocs.Count) then
    Exit;
  FDocs.Delete(AIndex);
  FTabs.RemoveTab(AIndex);
  ActiveChanged.Emit();
end;

procedure TEditorArea.CloseDoc(AIndex: Int);
var
  D: TEditorDoc;
begin
  if (AIndex < 0) or (AIndex >= FDocs.Count) then
    Exit;
  D := FDocs[AIndex];
  if not D.Modified or (Window() = nil) then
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
      I := Self.FDocs.IndexOf(D);
      if I < 0 then
        Exit;
      if (AResult = drYes) and Self.Save(D) then
        Self.Discard(I)
      else if AResult = drNo then
        Self.Discard(I);
    end);
end;

procedure TEditorArea.NextTab();
begin
  if FDocs.Count > 0 then
    FTabs.Current := (FTabs.Current + 1) mod FDocs.Count;
end;

procedure TEditorArea.PreviousTab();
begin
  if FDocs.Count > 0 then
    FTabs.Current := (FTabs.Current + FDocs.Count - 1) mod FDocs.Count;
end;

function TEditorArea.OverlayText(const APath: string; out AText: string): Boolean;
var
  I: Int;
begin
  I := IndexOfPath(APath);
  Result := (I >= 0) and FDocs[I].Modified;
  if Result then
    AText := FDocs[I].Editor.Text;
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
