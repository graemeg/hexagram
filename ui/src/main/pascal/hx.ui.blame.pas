{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Annotate with Git Blame in the window (docs/plan.adoc, "Git"), as
  IntelliJ IDEA shows it: each line's commit date and author in the
  gutter, and over one a popup with the commit, its author, date and
  message, whose hash opens the commit in the Git tool window. }

unit hx.ui.blame;

interface

uses
  SysUtils, Generics.Collections, bui.core.colour, bui.core.geometry, bui.core.signals,
  bui.toolkit.types, bui.toolkit.widget, bui.toolkit.layouts, bui.widgets.basic, bui.widgets.linkbutton,
  bui.widgets.codeedit,
  hx.vcs.log, hx.vcs.blame, hx.vcs.git;

const
  { An annotation's author, at most. }
  AnnotationAuthorBytes = 24;
  { The message lines the popup shows, at most. }
  PopupMessageLines = 20;

type
  { A file's blame, and the commits it names (their whole messages, for
    the popup). }
  TBlameResult = class
  public
    Blame: TBlame;
    Commits: TDictionary<string, TCommit>;
    { Why git could not blame it; '' when it did. }
    Error: string;
    constructor Create();
    { The commit of line ALine of the blamed text; nil when there is
      none. }
    function CommitOf(ALine: Int): TBlameCommit;
    { Its details; nil when git gave none. }
    function Details(const AHash: string): TCommit;
  end;

  { The popup over an annotation: the commit's hash (a link, opening it in
    the Git tool window), author, date and message. }
  TBlamePopup = class(TPopup)
  private
    FBox: TVBox;
    FHash: string;
    FLine: Int;
  protected
    function MeasureContent(const AConstraints: TSizeConstraints): TSizeF; override;
    procedure ArrangeContent(const ABounds: TRectF); override;
  public
    { The hash was clicked. }
    HashClicked: TSignal<string>;
    { ADetails may be nil (the summary is shown then). }
    constructor Create(ACommit: TBlameCommit; ADetails: TCommit; ALine: Int);
    procedure ReleaseHandlers(); override;
    property Hash: string read FHash;
    { The editor's line it is for. }
    property Line: Int read FLine;
  end;

{ Blame ARelPath as HEAD has it, and read its commits; never raises. }
function BlameFile(ARepo: TGitRepository; const ARelPath: string): TBlameResult;
{ The annotations of the current text's lines, AMap giving each its line
  in the blamed text (-1: changed since, none): the date and the author. }
function BlameAnnotations(AResult: TBlameResult; const AMap: TLineMap): TLineAnnotations;
function AnnotationText(ACommit: TBlameCommit): string;

implementation

uses
  bui.toolkit.theme;

const
  Pad = 10;
  PopupWidth = 460;

constructor TBlameResult.Create();
begin
  Commits := TDictionary<string, TCommit>.Create();
  Error := '';
end;

function TBlameResult.CommitOf(ALine: Int): TBlameCommit;
begin
  if (Blame = nil) or (ALine < 0) or (ALine >= Blame.Lines.Count) then
    Exit(nil);
  Result := Blame.Lines[ALine];
end;

function TBlameResult.Details(const AHash: string): TCommit;
begin
  if not Commits.TryGetValue(AHash, Result) then
    Result := nil;
end;

function BlameFile(ARepo: TGitRepository; const ARelPath: string): TBlameResult;
var
  C: TCommit;
begin
  Result := TBlameResult.Create();
  try
    Result.Blame := ARepo.Blame(ARelPath);
    for C in ARepo.Commits(Result.Blame.CommitHashes()) do
      Result.Commits[C.Hash] := C;
  except
    on E: Exception do
    begin
      Result.Blame := nil;
      Result.Error := E.Message;
    end;
  end;
end;

function AnnotationText(ACommit: TBlameCommit): string;
begin
  Result := FormatDate(ACommit.AuthorTime, ACommit.AuthorTz) + ' ' + ShortAuthor(ACommit.Author, AnnotationAuthorBytes);
end;

function BlameAnnotations(AResult: TBlameResult; const AMap: TLineMap): TLineAnnotations;
var
  I, N: Int;
  C: TBlameCommit;
begin
  SetLength(Result, Length(AMap));
  N := 0;
  for I := 0 to Length(AMap) - 1 do
  begin
    C := AResult.CommitOf(AMap[I]);
    if (C = nil) or C.Uncommitted() then
      Continue;
    Result[N] := LineAnnotation(I, AnnotationText(C), TColor.FromHex('#00000000'));
    N := N + 1;
  end;
  SetLength(Result, N);
end;

{ The first AMax lines of AText. }
function FirstLines(const AText: string; AMax: Int): string;
var
  I, N: Int;
begin
  N := 0;
  for I := 0 to Length(AText) - 1 do
    if AText[I] = 10 then
    begin
      N := N + 1;
      if N = AMax then
        Exit(Copy(AText, 0, I) + #10 + '…');
    end;
  Result := AText;
end;

constructor TBlamePopup.Create(ACommit: TBlameCommit; ADetails: TCommit; ALine: Int);
var
  Head: THBox;
  Link: TLinkButton;
  Who, When, Msg: TLabel;
  Mail: string;
begin
  inherited Create();
  TakesFocus := False;
  DismissOnOutsideClick := True;
  FHash := ACommit.Hash;
  FLine := ALine;
  HashClicked := TSignal<string>.Create();
  FBox := TVBox.Create(Self);
  FBox.Spacing := 6;
  Head := THBox.Create(FBox);
  Head.Spacing := 8;
  Link := TLinkButton.Create(Head, Copy(ACommit.Hash, 0, 8));
  Link.Tooltip := 'Show the commit in the Git tool window';
  Link.Clicked.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.HashClicked.Emit(Self.FHash);
    end);
  Mail := ACommit.AuthorMail;
  if Mail <> '' then
    Who := TLabel.Create(Head, ACommit.Author + ' <' + Mail + '>')
  else
    Who := TLabel.Create(Head, ACommit.Author);
  Who.Layout.VAlign := alCentre;
  When := TLabel.Create(FBox, FormatDateTime(ACommit.AuthorTime, ACommit.AuthorTz));
  When.ColorRole := crTextSecondary;
  When.Layout.HAlign := alStart;
  if ADetails <> nil then
    Msg := TLabel.Create(FBox, FirstLines(ADetails.Message(), PopupMessageLines))
  else
    Msg := TLabel.Create(FBox, ACommit.Summary);
  Msg.WordWrap := True;
  Msg.Layout.HAlign := alStretch;
end;

procedure TBlamePopup.ReleaseHandlers();
begin
  inherited ReleaseHandlers();
  if HashClicked <> nil then
    HashClicked.DisconnectAll();
end;

function TBlamePopup.MeasureContent(const AConstraints: TSizeConstraints): TSizeF;
var
  B: TSizeF;
begin
  B := FBox.Measure(TSizeConstraints.Loose(SizeF(PopupWidth - 2 * Pad, 2000)));
  Result := SizeF(B.Width + 2 * Pad, B.Height + 2 * Pad);
end;

procedure TBlamePopup.ArrangeContent(const ABounds: TRectF);
begin
  FBox.Arrange(RectF(ABounds.Left + Pad, ABounds.Top + Pad, ABounds.Width - 2 * Pad, ABounds.Height - 2 * Pad));
end;

end.
