{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The Hierarchy tool window: Call Hierarchy (Ctrl+Alt+H).

  The routine at the root, its callers below it, and theirs below each
  caller when it is expanded (asked for then, through the callers
  function).  Activating a caller goes to its first call. }

unit hx.ui.hierarchypanel;

interface

uses
  Generics.Collections,
  cui.core.signals,
  cui.toolkit.widget, cui.toolkit.layouts,
  cui.widgets.basic, cui.widgets.views,
  hx.core.search, hx.index.usages;

type
  { The callers of the routine whose name is at AOffset of APath. }
  TCallersFunc = reference to function(const APath: string; AOffset: Int): TList<TCaller>;

  THierarchyPanel = class(TVBox)
  private
    FTitle: TLabel;
    FTree: TTreeView;
    FCallers: TCallersFunc;
    procedure Fill(AItem: TTreeItem);
  public
    { A call was chosen: its file, line and column. }
    CallActivated: TSignal<TSearchHit>;
    constructor Create(AParent: TWidget; ACallers: TCallersFunc);
    { The callers of AName, declared at AOffset of APath. }
    procedure ShowCallers(const AName, APath: string; AOffset: Int);
    { The visible rows, each indented by two spaces a level. }
    function Rows(): TList<string>;
    function Title(): string;
    property Tree: TTreeView read FTree;
  end;

implementation

uses
  SysUtils;

type
  { What a row stands for: a routine (its declaration, for its own
    callers) and the calls it makes to its parent's routine. }
  TCallerNode = class
  public
    Path: string;
    Offset: Int;
    Calls: TList<TSearchHit>;
  end;

constructor THierarchyPanel.Create(AParent: TWidget; ACallers: TCallersFunc);
begin
  inherited Create(AParent);
  FCallers := ACallers;
  CallActivated := TSignal<TSearchHit>.Create();
  FTitle := TLabel.Create(Self, '');
  FTree := TTreeView.Create(Self);
  FTree.Expanding.Connect(procedure [Weak Self] (AItem: TTreeItem)
    begin
      if (Self <> nil) and (AItem.ChildCount() = 0) then
        Self.Fill(AItem);
    end);
  FTree.Activated.Connect(procedure [Weak Self] (ARow: Int)
    var
      N: TCallerNode;
    begin
      if Self = nil then
        Exit;
      N := TCallerNode(Self.FTree.ItemAt(ARow).Data);
      if (N <> nil) and (N.Calls <> nil) and (N.Calls.Count > 0) then
        Self.CallActivated.Emit(N.Calls[0]);
    end);
end;

procedure THierarchyPanel.Fill(AItem: TTreeItem);
var
  N, CN: TCallerNode;
  C: TCaller;
  Child: TTreeItem;
  Detail: string;
begin
  N := TCallerNode(AItem.Data);
  if (N = nil) or (N.Offset < 0) then
    Exit;
  for C in FCallers(N.Path, N.Offset) do
  begin
    Child := AItem.Add(C.Name);
    CN := TCallerNode.Create();
    CN.Path := C.Path;
    CN.Offset := C.Offset;
    CN.Calls := C.Calls;
    Child.Data := CN;
    Detail := ExtractFileName(C.Path);
    if C.Calls.Count > 1 then
      Detail := Detail + '  (' + IntToStr(C.Calls.Count) + ' calls)';
    Child.Detail := Detail;
    { A main block is called by nothing. }
    Child.MayHaveChildren := C.Offset >= 0;
  end;
  AItem.MayHaveChildren := AItem.ChildCount() > 0;
end;

procedure THierarchyPanel.ShowCallers(const AName, APath: string; AOffset: Int);
var
  Root: TTreeItem;
  N: TCallerNode;
begin
  FTitle.Text := 'Callers of ' + AName;
  FTree.ClearRoots();
  Root := FTree.AddRoot(AName);
  N := TCallerNode.Create();
  N.Path := APath;
  N.Offset := AOffset;
  Root.Data := N;
  Root.Detail := ExtractFileName(APath);
  Fill(Root);
  Root.Expanded := True;
  FTree.ItemsChanged();
end;

function THierarchyPanel.Rows(): TList<string>;
var
  I, J: Int;
  It: TTreeItem;
  Indent: string;
begin
  Result := TList<string>.Create();
  for I := 0 to FTree.RowCount() - 1 do
  begin
    It := FTree.ItemAt(I);
    Indent := '';
    for J := 1 to It.Depth() do
      Indent := Indent + '  ';
    Result.Add(Indent + It.Text);
  end;
end;

function THierarchyPanel.Title(): string;
begin
  Result := FTitle.Text;
end;

end.
