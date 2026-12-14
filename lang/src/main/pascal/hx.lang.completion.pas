{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Basic completion (Ctrl+Space): the names that fit where the caret is,
  from the resolver (hx.lang.resolve VisibleNames), then Blaise's keywords
  and the compiler's built-in routines, types and constants.

  The text is completed as IntelliJ IDEA does: an identifier is put after
  the caret, so that the code around it parses as it will when the name
  is written, and the resolver looks up what that identifier could be. }
unit hx.lang.completion;

interface

uses
  hx.lang.tree, hx.lang.resolve;

type
  TCompletion = record
    { False where nothing completes (in a comment or a string). }
    Ok: Boolean;
    { Where the name being written starts, and what is written of it. }
    Start: Int;
    Prefix: string;
    { After a dot: members only. }
    Members: Boolean;
    { Unfiltered, nearest first; keywords and built-ins last. }
    Items: TNameItems;
    { Smart completion: the type expected at the caret. }
    Expected: string;
  end;

{ ABase, when given, is AText's tree (an editor's): only the declaration
  or block around AOffset is parsed again. }
function CompletionAt(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc;
  ABase: TGreen = nil): TCompletion;
{ Smart completion (Ctrl+Shift+Space): only the names whose value fits the
  type expected at AOffset (hx.lang.resolve FittingNamesIn).  Not Ok where
  no type is expected. }
function SmartCompletionAt(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc;
  ABase: TGreen = nil): TCompletion;

implementation

uses
  SysUtils, Generics.Collections, hx.lang.parser, hx.lang.incremental;

const
  { Put after the caret: no source names a thing so. }
  Dummy = 'HexagramCompletionHere';

  Keywords: array[0..51] of string = ('and', 'array', 'as', 'begin', 'case', 'class', 'const', 'constructor',
    'destructor', 'div', 'do', 'downto', 'else', 'end', 'except', 'exit', 'finalization', 'finally', 'for',
    'function', 'if', 'implementation', 'in', 'inherited', 'initialization', 'interface', 'is', 'mod', 'nil',
    'not', 'of', 'or', 'out', 'procedure', 'program', 'property', 'raise', 'record', 'repeat', 'set', 'shl',
    'shr', 'then', 'to', 'try', 'type', 'unit', 'until', 'uses', 'var', 'while', 'xor');

  { The compiler's built-ins (Blaise uSymbolTable RegisterBuiltins and its
    intrinsics) that a program writes most. }
  BuiltinRoutines: array[0..23] of string = ('Abs', 'Assigned', 'Chr', 'Copy', 'Dec', 'Delete', 'Exclude', 'Halt',
    'High', 'Inc', 'Include', 'Insert', 'Length', 'Low', 'Move', 'Ord', 'ParamCount', 'ParamStr', 'Pos',
    'SetLength', 'SizeOf', 'Write', 'WriteLn', 'ReadLn');
  BuiltinTypes: array[0..16] of string = ('Boolean', 'Byte', 'Float32', 'Float64', 'Int', 'Int8', 'Int16', 'Int32',
    'Int64', 'Pointer', 'string', 'TObject', 'UInt', 'UInt8', 'UInt16', 'UInt32', 'UInt64');
  BuiltinConstants: array[0..3] of string = ('False', 'True', 'MaxInt', 'LineEnding');

function IsIdentByte(B: Byte): Boolean;
begin
  Result := (B = 95) or ((B >= 48) and (B <= 57)) or ((B >= 65) and (B <= 90)) or ((B >= 97) and (B <= 122));
end;

function Item(const AName: string; AKind: TNameKind): TNameItem;
begin
  Result.Name := AName;
  Result.Detail := '';
  Result.Kind := AKind;
  Result.Params := AKind = nkRoutine;
end;

{ AText with the dummy name put at AOffset, and its tree; False where
  nothing completes (in a number). }
function Prepare(const AText: string; AOffset: Int; ABase: TGreen; var C: TCompletion; out AWith: string;
  out ATree: TGreen): Boolean;
var
  S: Int;
begin
  C.Ok := False;
  C.Members := False;
  C.Expected := '';
  C.Items := TNameItems.Create();
  S := AOffset;
  while (S > 0) and IsIdentByte(AText[S - 1]) do
    S := S - 1;
  C.Start := S;
  C.Prefix := Copy(AText, S, AOffset - S);
  if (C.Prefix <> '') and (C.Prefix[0] >= 48) and (C.Prefix[0] <= 57) then
    Exit(False);
  AWith := Copy(AText, 0, AOffset) + Dummy + Copy(AText, AOffset, Length(AText) - AOffset);
  if (ABase <> nil) and (ABase.Width = Length(AText)) then
    ATree := Reparse(ABase, AWith, AOffset, 0, Length(Dummy)).Tree
  else
    ATree := Parse(AWith);
  Result := True;
end;

function SmartCompletionAt(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc;
  ABase: TGreen = nil): TCompletion;
var
  Text, Expected: string;
  Members: Boolean;
  Tree: TGreen;
  Items: TNameItems;
begin
  if not Prepare(AText, AOffset, ABase, Result, Text, Tree) then
    Exit;
  Items := FittingNamesIn(APath + '#completion', Text, Tree, Result.Start, AUnits, Members, Expected);
  if Items = nil then
    Exit;
  Result.Ok := True;
  Result.Members := Members;
  Result.Expected := Expected;
  Result.Items := Items;
end;

function CompletionAt(const APath, AText: string; AOffset: Int; AUnits: TUnitSourceFunc;
  ABase: TGreen = nil): TCompletion;
var
  S: Int;
  Text, W: string;
  Members: Boolean;
  Tree: TGreen;
begin
  if not Prepare(AText, AOffset, ABase, Result, Text, Tree) then
    Exit;
  S := Result.Start;
  Result.Items := VisibleNamesIn(APath + '#completion', Text, Tree, S, AUnits, Members);
  if Result.Items = nil then
  begin
    Result.Items := TNameItems.Create();
    Exit;
  end;
  Result.Ok := True;
  Result.Members := Members;
  if Members then
    Exit;
  for W in Keywords do
    Result.Items.Add(Item(W, nkKeyword));
  for W in BuiltinRoutines do
    Result.Items.Add(Item(W, nkRoutine));
  for W in BuiltinTypes do
    Result.Items.Add(Item(W, nkType));
  for W in BuiltinConstants do
    Result.Items.Add(Item(W, nkConstant));
end;

end.
