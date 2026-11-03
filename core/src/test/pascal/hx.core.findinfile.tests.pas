{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.core.findinfile.tests;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, hx.core.search, hx.core.findinfile;

type
  TFindInFileTests = class(TTestCase)
  private
    function Hits(const AText, APattern: string): TList<TSearchHit>;
  published
    procedure TestNextFromCaret;
    procedure TestNextWraps;
    procedure TestPreviousFromCaret;
    procedure TestPreviousWraps;
    procedure TestNoHits;
    procedure TestHitAt;
    procedure TestReplaceAll;
    procedure TestReplaceAllKeepsLineEndings;
    procedure TestReplaceAllNoHits;
  end;

implementation

const
  Text = 'foo bar foo' + #10 + 'bar' + #10 + 'foo';

function TFindInFileTests.Hits(const AText, APattern: string): TList<TSearchHit>;
begin
  Result := TList<TSearchHit>.Create();
  SearchText('', AText, APattern, SearchOptions(False, False), Result, 1000);
end;

procedure TFindInFileTests.TestNextFromCaret;
var
  H: TList<TSearchHit>;
begin
  H := Hits(Text, 'foo');
  AssertEquals(3, H.Count);
  AssertEquals('at a hit', 0, NextHit(H, 0, 0, True));
  AssertEquals('inside the first', 1, NextHit(H, 0, 1, True));
  AssertEquals('next line', 2, NextHit(H, 1, 0, True));
end;

procedure TFindInFileTests.TestNextWraps;
var
  H: TList<TSearchHit>;
begin
  H := Hits(Text, 'foo');
  AssertEquals(0, NextHit(H, 2, 1, True));
end;

procedure TFindInFileTests.TestPreviousFromCaret;
var
  H: TList<TSearchHit>;
begin
  H := Hits(Text, 'foo');
  { Backwards finds the last hit that starts before the position. }
  AssertEquals(1, NextHit(H, 2, 0, False));
  AssertEquals(0, NextHit(H, 0, 8, False));
end;

procedure TFindInFileTests.TestPreviousWraps;
var
  H: TList<TSearchHit>;
begin
  H := Hits(Text, 'foo');
  AssertEquals(2, NextHit(H, 0, 0, False));
end;

procedure TFindInFileTests.TestNoHits;
var
  H: TList<TSearchHit>;
begin
  H := Hits(Text, 'zzz');
  AssertEquals(-1, NextHit(H, 0, 0, True));
  AssertEquals(-1, NextHit(H, 0, 0, False));
end;

procedure TFindInFileTests.TestHitAt;
var
  H: TList<TSearchHit>;
begin
  H := Hits(Text, 'foo');
  AssertEquals(1, HitAt(H, 0, 8, 0, 11));
  AssertEquals('not exactly a hit', -1, HitAt(H, 0, 8, 0, 10));
end;

procedure TFindInFileTests.TestReplaceAll;
var
  H: TList<TSearchHit>;
begin
  H := Hits(Text, 'foo');
  AssertEquals('quux bar quux' + #10 + 'bar' + #10 + 'quux', ReplaceHits(Text, H, 'quux'));
end;

procedure TFindInFileTests.TestReplaceAllKeepsLineEndings;
var
  H: TList<TSearchHit>;
  S: string;
begin
  S := 'a' + #13#10 + 'xa';
  H := Hits(S, 'a');
  AssertEquals('b' + #13#10 + 'xb', ReplaceHits(S, H, 'b'));
end;

procedure TFindInFileTests.TestReplaceAllNoHits;
var
  H: TList<TSearchHit>;
begin
  H := Hits(Text, 'zzz');
  AssertEquals(Text, ReplaceHits(Text, H, 'q'));
end;

initialization
  RegisterTest(TFindInFileTests);
end.
