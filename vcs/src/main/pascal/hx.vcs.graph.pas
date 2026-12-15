{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The Git log's graph (docs/plan.adoc, "Git": log with graph): a lane for
  each line of history, laid out row by row over the commits in the order
  git log gives them (children before their parents).

  A lane waits for a commit.  The commit's node is in the first lane
  waiting for it (a new lane at the right when none is: a branch's tip);
  the other lanes waiting for it end there.  Its first parent takes over
  its lane; each other parent goes to a lane already waiting for it, or
  to a new one at the right.  Lanes that end let the lanes right of them
  move left.  Each row is drawn in two halves: Top, from the row's top
  edge to the node's height, and Bottom, from there to the next row. }

unit hx.vcs.graph;

interface

uses
  Generics.Collections, hx.vcs.log;

type
  { A line in one half of a row, from lane FromLane at its top to ToLane
    at its bottom; Color indexes a palette (lanes keep theirs). }
  TGraphEdge = record
    FromLane, ToLane: Int;
    Color: Int;
  end;

  TGraphRow = class
  public
    { The commit's node. }
    Lane: Int;
    Color: Int;
    Top, Bottom: TList<TGraphEdge>;
    { The lanes the row uses: its graph's width in lanes. }
    Width: Int;
    constructor Create();
  end;

function LayoutGraph(ACommits: TList<TCommit>): TList<TGraphRow>;

implementation

type
  TLane = record
    Hash: string;
    Color: Int;
    { The lane in the row above it came from (the node's for a new one). }
    Origin: Int;
  end;

constructor TGraphRow.Create();
begin
  Top := TList<TGraphEdge>.Create();
  Bottom := TList<TGraphEdge>.Create();
end;

function Edge(AFrom, ATo, AColor: Int): TGraphEdge;
begin
  Result.FromLane := AFrom;
  Result.ToLane := ATo;
  Result.Color := AColor;
end;

function Lane(const AHash: string; AColor, AOrigin: Int): TLane;
begin
  Result.Hash := AHash;
  Result.Color := AColor;
  Result.Origin := AOrigin;
end;

function LayoutGraph(ACommits: TList<TCommit>): TList<TGraphRow>;
var
  Lanes, After: TList<TLane>;
  C: TCommit;
  R: TGraphRow;
  Above, Node, I, J, K, NextColor: Int;
  Found: Boolean;
begin
  Result := TList<TGraphRow>.Create();
  Lanes := TList<TLane>.Create();
  NextColor := 0;
  for C in ACommits do
  begin
    R := TGraphRow.Create();
    Above := Lanes.Count;
    Node := -1;
    for I := 0 to Lanes.Count - 1 do
      if (Node < 0) and (Lanes[I].Hash = C.Hash) then
        Node := I;
    if Node < 0 then
    begin
      Node := Lanes.Count;
      Lanes.Add(Lane(C.Hash, NextColor, Node));
      NextColor := NextColor + 1;
    end;
    R.Lane := Node;
    R.Color := Lanes[Node].Color;
    { The top half: the lanes from above, those waiting for this commit
      meeting at its node. }
    for I := 0 to Above - 1 do
      if Lanes[I].Hash = C.Hash then
        R.Top.Add(Edge(I, Node, Lanes[I].Color))
      else
        R.Top.Add(Edge(I, I, Lanes[I].Color));
    { The lanes below: the others go on, the node's goes to the first
      parent. }
    After := TList<TLane>.Create();
    for I := 0 to Lanes.Count - 1 do
      if I = Node then
      begin
        if C.Parents.Count > 0 then
          After.Add(Lane(C.Parents[0], Lanes[I].Color, I));
      end
      else if Lanes[I].Hash <> C.Hash then
        After.Add(Lane(Lanes[I].Hash, Lanes[I].Color, I));
    for J := 0 to After.Count - 1 do
      R.Bottom.Add(Edge(After[J].Origin, J, After[J].Color));
    for K := 1 to C.Parents.Count - 1 do
    begin
      Found := False;
      for J := 0 to After.Count - 1 do
        if not Found and (After[J].Hash = C.Parents[K]) then
        begin
          R.Bottom.Add(Edge(Node, J, After[J].Color));
          Found := True;
        end;
      if not Found then
      begin
        After.Add(Lane(C.Parents[K], NextColor, Node));
        NextColor := NextColor + 1;
        R.Bottom.Add(Edge(Node, After.Count - 1, After[After.Count - 1].Color));
      end;
    end;
    R.Width := Lanes.Count;
    if After.Count > R.Width then
      R.Width := After.Count;
    Lanes := After;
    Result.Add(R);
  end;
end;

end.
