{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.vcs.graph.tests;

interface

uses
  SysUtils, StrUtils, Generics.Collections, blaise.testing, hx.vcs.log, hx.vcs.graph;

type
  TGraphTests = class(TTestCase)
  private
    FCommits: TList<TCommit>;
    procedure Add(const AHash, AParents: string);
    function Row(ARows: TList<TGraphRow>; AIndex: Int): string;
  protected
    procedure SetUp; override;
  published
    procedure TestLinearHistory;
    procedure TestBranchAndMerge;
    procedure TestTwoTipsSharingAParent;
    procedure TestOctopusAndParentAlreadyInALane;
    procedure TestALaneLeftOfAnEndingOneMovesOver;
    procedure TestColoursFollowTheirLanes;
    procedure TestParentNotLoaded;
  end;

implementation

procedure TGraphTests.SetUp;
begin
  FCommits := TList<TCommit>.Create();
end;

procedure TGraphTests.Add(const AHash, AParents: string);
var
  C: TCommit;
  P: string;
begin
  C := TCommit.Create();
  C.Hash := AHash;
  for P in SplitChar(AParents, 32) do
    if P <> '' then
      C.Parents.Add(P);
  FCommits.Add(C);
end;

{ 'lane 1 | 0>0 1>1 | 0>0 1>0': the node's lane, then the top half's
  edges and the bottom half's, each from>to. }
function TGraphTests.Row(ARows: TList<TGraphRow>; AIndex: Int): string;
var
  R: TGraphRow;
  E: TGraphEdge;
begin
  R := ARows[AIndex];
  Result := 'lane ' + IntToStr(R.Lane) + ' |';
  for E in R.Top do
    Result := Result + ' ' + IntToStr(E.FromLane) + '>' + IntToStr(E.ToLane);
  Result := Result + ' |';
  for E in R.Bottom do
    Result := Result + ' ' + IntToStr(E.FromLane) + '>' + IntToStr(E.ToLane);
end;

procedure TGraphTests.TestLinearHistory;
var
  R: TList<TGraphRow>;
begin
  Add('c', 'b');
  Add('b', 'a');
  Add('a', '');
  R := LayoutGraph(FCommits);
  AssertEquals(3, R.Count);
  AssertEquals('lane 0 | | 0>0', Row(R, 0));
  AssertEquals('lane 0 | 0>0 | 0>0', Row(R, 1));
  AssertEquals('the root ends its lane', 'lane 0 | 0>0 |', Row(R, 2));
  AssertEquals(1, R[1].Width);
end;

procedure TGraphTests.TestBranchAndMerge;
var
  R: TList<TGraphRow>;
begin
  Add('m', 'a b');
  Add('b', 'a');
  Add('a', 'r');
  Add('r', '');
  R := LayoutGraph(FCommits);
  AssertEquals('a merge opens a lane for its second parent', 'lane 0 | | 0>0 0>1', Row(R, 0));
  AssertEquals('lane 1 | 0>0 1>1 | 0>0 1>1', Row(R, 1));
  AssertEquals('the branch joins its parent', 'lane 0 | 0>0 1>0 | 0>0', Row(R, 2));
  AssertEquals('lane 0 | 0>0 |', Row(R, 3));
  AssertEquals(2, R[1].Width);
end;

procedure TGraphTests.TestTwoTipsSharingAParent;
var
  R: TList<TGraphRow>;
begin
  Add('x', 'p');
  Add('y', 'p');
  Add('p', '');
  R := LayoutGraph(FCommits);
  AssertEquals('lane 0 | | 0>0', Row(R, 0));
  AssertEquals('a second tip takes a new lane', 'lane 1 | 0>0 | 0>0 1>1', Row(R, 1));
  AssertEquals('lane 0 | 0>0 1>0 |', Row(R, 2));
end;

procedure TGraphTests.TestOctopusAndParentAlreadyInALane;
var
  R: TList<TGraphRow>;
begin
  Add('t', 'b');
  Add('m', 'a b c');
  Add('a', '');
  Add('b', '');
  Add('c', '');
  R := LayoutGraph(FCommits);
  AssertEquals('lane 0 | | 0>0', Row(R, 0));
  AssertEquals('to the lane already waiting for b, and a new one for c',
    'lane 1 | 0>0 | 0>0 1>1 1>0 1>2', Row(R, 1));
end;

procedure TGraphTests.TestALaneLeftOfAnEndingOneMovesOver;
var
  R: TList<TGraphRow>;
begin
  Add('x', 'a');
  Add('y', 'b');
  Add('z', 'c');
  Add('b', '');
  Add('c', '');
  Add('a', '');
  R := LayoutGraph(FCommits);
  AssertEquals('lane 1 | 0>0 1>1 2>2 | 0>0 2>1', Row(R, 3));
  AssertEquals('lane 1 | 0>0 1>1 | 0>0', Row(R, 4));
end;

procedure TGraphTests.TestColoursFollowTheirLanes;
var
  R: TList<TGraphRow>;
begin
  Add('m', 'a b');
  Add('b', 'a');
  Add('a', '');
  R := LayoutGraph(FCommits);
  AssertTrue('the branch has its own colour', R[0].Color <> R[1].Color);
  AssertEquals('its edge keeps it', R[1].Color, R[1].Bottom[1].Color);
  AssertEquals('the joining edge too', R[1].Color, R[2].Top[1].Color);
  AssertEquals(R[0].Color, R[2].Color);
end;

procedure TGraphTests.TestParentNotLoaded;
var
  R: TList<TGraphRow>;
begin
  Add('b', 'a');
  R := LayoutGraph(FCommits);
  AssertEquals('the lane runs on, out of the list', 'lane 0 | | 0>0', Row(R, 0));
end;

initialization
  RegisterTest(TGraphTests);

end.
