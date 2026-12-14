{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The Project tool window (Alt+1): the project directory, loaded as it is
  opened, with module directories and source and test roots marked, build
  output and hidden directories left out, and External Libraries holding
  the read-only sources of installed artefacts (docs/plan.adoc, "Project
  model and PasBuild"). }

unit hx.ui.projecttree;

interface

uses
  Generics.Collections,
  bui.core.signals, bui.core.geometry, bui.core.colour, bui.toolkit.widget, bui.widgets.views,
  hx.core.files, hx.project.model;

type
  { A file's text colour (its version control status); alpha 0 for the
    theme's. }
  TPathColorFunc = reference to function(const APath: string): TColor;

  TNodeInfo = class
  public
    Path: string;
    IsDir: Boolean;
    ReadOnly: Boolean;
  end;

  TProjectTree = class(TTreeView)
  private
    FProject: TProject;
    FFs: IFileSystem;
    procedure Fill(AItem: TTreeItem);
    function NodeOf(AItem: TTreeItem): TNodeInfo;
    function DirIcon(const APath: string): string;
    function ModuleAt(const APath: string): TModule;
    procedure ColorItem(AItem: TTreeItem);
    procedure RecolorBelow(AItem: TTreeItem);
  public
    { Colours the files as they load and at Recolor; nil for none. }
    StatusColor: TPathColorFunc;
    { The statuses changed: every loaded file takes its colour again. }
    procedure Recolor();
    { A file was opened (double-click or Enter). }
    FileActivated: TSignal<string>;
    constructor Create(AParent: TWidget; AProject: TProject; AFs: IFileSystem);
    procedure Rebuild();
    { Expand the tree down to APath and select it; False when it is not in
      the tree. }
    function Reveal(const APath: string): Boolean;
    { APath's entries changed on disk: when its directory is loaded, it is
      listed again, keeping what was expanded below it. }
    procedure RefreshDir(const APath: string);
    function PathOfRow(ARow: Int): string;
    { The directory New creates in from ARow: a directory, a file's own
      directory, the project's below the rows (-1); '' in External
      Libraries, which are read-only. }
    function NewDirOfRow(ARow: Int): string;
    { Where a menu for ARow shows, in the tree's coordinates. }
    function RowMenuPoint(ARow: Int): TPointF;
  end;

implementation

uses
  SysUtils, hx.core.paths, hx.project.files, hx.ui.icons;

constructor TProjectTree.Create(AParent: TWidget; AProject: TProject; AFs: IFileSystem);
begin
  inherited Create(AParent);
  FProject := AProject;
  FFs := AFs;
  FileActivated := TSignal<string>.Create();
  AccessibleName := 'Project';
  Expanding.Connect(procedure [Weak Self] (AItem: TTreeItem)
    begin
      if Self <> nil then
        Self.Fill(AItem);
    end);
  Activated.Connect(procedure [Weak Self] (ARow: Int)
    var
      It: TTreeItem;
      N: TNodeInfo;
    begin
      if Self = nil then
        Exit;
      It := Self.ItemAt(ARow);
      N := Self.NodeOf(It);
      if N = nil then
        Exit;
      if N.IsDir then
        Self.SetExpanded(It, not It.Expanded)
      else
        Self.FileActivated.Emit(N.Path);
    end);
  Rebuild();
end;

function TProjectTree.NodeOf(AItem: TTreeItem): TNodeInfo;
begin
  if (AItem = nil) or (AItem.Data = nil) then
    Exit(nil);
  Result := TNodeInfo(AItem.Data);
end;

function TProjectTree.ModuleAt(const APath: string): TModule;
var
  I: Int;
begin
  for I := 0 to FProject.Modules.Count - 1 do
    if FProject.Modules[I].ProjectDir = APath then
      Exit(FProject.Modules[I]);
  Result := nil;
end;

function TProjectTree.DirIcon(const APath: string): string;
var
  I: Int;
begin
  if ModuleAt(APath) <> nil then
    Exit('module');
  for I := 0 to FProject.Modules.Count - 1 do
  begin
    if FProject.Modules[I].SourceRoot = APath then
      Exit('sourceRoot');
    if FProject.Modules[I].TestRoot = APath then
      Exit('testRoot');
  end;
  Result := 'folder';
end;

function NewNode(const APath: string; AIsDir, AReadOnly: Boolean): TNodeInfo;
begin
  Result := TNodeInfo.Create();
  Result.Path := APath;
  Result.IsDir := AIsDir;
  Result.ReadOnly := AReadOnly;
end;

procedure TProjectTree.Fill(AItem: TTreeItem);
var
  N: TNodeInfo;
  E: TList<TDirEntry>;
  I, Pass: Int;
  Child: TTreeItem;
  P, Text: string;
  M: TModule;
begin
  N := NodeOf(AItem);
  if (N = nil) or not N.IsDir then
    Exit;
  E := FFs.List(N.Path);
  { Directories first, then files, each sorted by name. }
  for Pass := 0 to 1 do
    for I := 0 to E.Count - 1 do
    begin
      if E[I].IsDir <> (Pass = 0) then
        Continue;
      if E[I].IsDir and IsSkippedDirectory(E[I].Name) then
        Continue;
      P := JoinPath(N.Path, E[I].Name);
      Text := E[I].Name;
      M := nil;
      if E[I].IsDir then
        M := ModuleAt(P);
      if (M <> nil) and (M.Name <> E[I].Name) then
        Text := E[I].Name + '  [' + M.Name + ']';
      Child := AItem.Add(Text);
      Child.Data := NewNode(P, E[I].IsDir, N.ReadOnly);
      if E[I].IsDir then
      begin
        Child.Icon := Icon(DirIcon(P));
        Child.MayHaveChildren := True;
      end
      else
      begin
        Child.Icon := FileIcon(E[I].Name);
        ColorItem(Child);
      end;
    end;
end;

procedure TProjectTree.ColorItem(AItem: TTreeItem);
var
  N: TNodeInfo;
begin
  N := NodeOf(AItem);
  if (N = nil) or N.IsDir then
    Exit;
  if StatusColor = nil then
    AItem.TextColor := TColor.FromHex('#00000000')
  else
    AItem.TextColor := StatusColor(N.Path);
end;

procedure TProjectTree.RecolorBelow(AItem: TTreeItem);
var
  I: Int;
begin
  ColorItem(AItem);
  for I := 0 to AItem.ChildCount() - 1 do
    RecolorBelow(AItem.Child(I));
end;

procedure TProjectTree.Recolor();
var
  I: Int;
begin
  for I := 0 to RootCount() - 1 do
    RecolorBelow(Root(I));
  Invalidate();
end;

procedure TProjectTree.Rebuild();
var
  Root, Libs, L: TTreeItem;
  I: Int;
  Lib: TLibrary;
begin
  ClearRoots();
  Root := AddRoot(FProject.Name);
  Root.Data := NewNode(FProject.ProjectDir, True, False);
  Root.Icon := Icon('module');
  Fill(Root);
  Root.Expanded := True;
  if FProject.Libraries.Count > 0 then
  begin
    Libs := AddRoot('External Libraries');
    Libs.Icon := Icon('libraryFolder');
    for I := 0 to FProject.Libraries.Count - 1 do
    begin
      Lib := FProject.Libraries[I];
      L := Libs.Add(Lib.Name + '  ' + Lib.Version);
      L.Icon := Icon('library');
      if Lib.SourceDir <> '' then
      begin
        L.Data := NewNode(Lib.SourceDir, True, True);
        L.MayHaveChildren := True;
      end;
    end;
  end;
  ItemsChanged();
end;

function TProjectTree.PathOfRow(ARow: Int): string;
var
  N: TNodeInfo;
begin
  N := NodeOf(ItemAt(ARow));
  if N = nil then
    Result := ''
  else
    Result := N.Path;
end;

function TProjectTree.NewDirOfRow(ARow: Int): string;
var
  N: TNodeInfo;
begin
  if ARow < 0 then
    Exit(FProject.ProjectDir);
  N := NodeOf(ItemAt(ARow));
  if (N = nil) or N.ReadOnly then
    Exit('');
  if N.IsDir then
    Result := N.Path
  else
    Result := ParentDir(N.Path);
end;

function TProjectTree.RowMenuPoint(ARow: Int): TPointF;
begin
  if ARow < 0 then
    Exit(ContextPoint);
  Result := PointF(24, HeaderHeight() + (ARow + 1) * RowHeight() - ScrollY);
end;

function Under(const AChild, ADir: string): Boolean;
begin
  Result := (AChild = ADir) or (Copy(AChild, 0, Length(ADir) + 1) = ADir + '/');
end;

procedure TProjectTree.RefreshDir(const APath: string);
var
  Item: TTreeItem;
  I: Int;
  Found: Boolean;
  N: TNodeInfo;
  Open: TList<string>;

  procedure NoteOpen(AItem: TTreeItem);
  var
    J: Int;
    C: TNodeInfo;
  begin
    for J := 0 to AItem.ChildCount() - 1 do
      if AItem.Child(J).Expanded then
      begin
        C := NodeOf(AItem.Child(J));
        if C <> nil then
          Open.Add(C.Path);
        NoteOpen(AItem.Child(J));
      end;
  end;

  procedure Reopen(AItem: TTreeItem);
  var
    J: Int;
    C: TNodeInfo;
  begin
    for J := 0 to AItem.ChildCount() - 1 do
    begin
      C := NodeOf(AItem.Child(J));
      if (C <> nil) and C.IsDir and (Open.IndexOf(C.Path) >= 0) then
      begin
        Fill(AItem.Child(J));
        AItem.Child(J).Expanded := True;
        Reopen(AItem.Child(J));
      end;
    end;
  end;

begin
  Item := nil;
  for I := 0 to RootCount() - 1 do
  begin
    N := NodeOf(Root(I));
    if (N <> nil) and Under(APath, N.Path) then
    begin
      Item := Root(I);
      Break;
    end;
  end;
  while Item <> nil do
  begin
    N := NodeOf(Item);
    if N.Path = APath then
      Break;
    Found := False;
    for I := 0 to Item.ChildCount() - 1 do
    begin
      N := NodeOf(Item.Child(I));
      if (N <> nil) and N.IsDir and Under(APath, N.Path) then
      begin
        Item := Item.Child(I);
        Found := True;
        Break;
      end;
    end;
    if not Found then
      Item := nil;
  end;
  { Not loaded: it is listed when it is expanded (an expanded one may be
    empty). }
  if (Item = nil) or ((Item.ChildCount() = 0) and not Item.Expanded) then
    Exit;
  Open := TList<string>.Create();
  NoteOpen(Item);
  Item.ClearChildren();
  Fill(Item);
  Reopen(Item);
  ItemsChanged();
end;

function TProjectTree.Reveal(const APath: string): Boolean;
var
  Item: TTreeItem;
  I: Int;
  Found: Boolean;
  N: TNodeInfo;
begin
  Result := False;
  Item := nil;
  for I := 0 to RootCount() - 1 do
  begin
    N := NodeOf(Root(I));
    if (N <> nil) and Under(APath, N.Path) then
    begin
      Item := Root(I);
      Break;
    end;
  end;
  if Item = nil then
    Exit;
  while True do
  begin
    N := NodeOf(Item);
    if N.Path = APath then
      Break;
    if not Item.Expanded then
      SetExpanded(Item, True);
    Found := False;
    for I := 0 to Item.ChildCount() - 1 do
    begin
      N := NodeOf(Item.Child(I));
      if (N <> nil) and Under(APath, N.Path) then
      begin
        Item := Item.Child(I);
        Found := True;
        Break;
      end;
    end;
    if not Found then
      Exit;
  end;
  SelectRow(RowOf(Item));
  ScrollToRow(RowOf(Item));
  Result := True;
end;

end.
