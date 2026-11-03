{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The main window.  Phase 0: a placeholder that shows the resolved project,
  proving the composition (canvas-ui from installed artefacts, the domain,
  the PasBuild adapter).  The tool-window shell replaces it in Phase 1. }

unit hx.app.mainwindow;

interface

uses
  cui.core.geometry,
  cui.toolkit.types, cui.toolkit.theme, cui.toolkit.widget, cui.toolkit.layouts,
  cui.widgets.basic,
  hx.project.model;

type
  THexagramWindow = class(TWindow)
  public
    { AProject may be nil (no project open); AProblem explains why. }
    constructor Create(AApp: TApplication; AProject: TProject; const AProblem: string);
  end;

implementation

uses
  SysUtils;

constructor THexagramWindow.Create(AApp: TApplication; AProject: TProject; const AProblem: string);
var
  Root: TVBox;
  Heading, Line: TLabel;
  I: Int;
begin
  inherited Create(AApp, 'Hexagram — the Blaise IDE', 1100, 720);
  Root := TVBox.Create(nil);
  Root.Padding := TInsets.Uniform(16);
  Root.Spacing := 8;

  Heading := TLabel.Create(Root, 'Hexagram');
  Heading.TextStyle := tsHeading1;
  Heading.Layout.HAlign := alStart;

  if AProject = nil then
  begin
    Line := TLabel.Create(Root, 'No project open.  Start with: hexagram <project.xml>');
    Line.ColorRole := crTextSecondary;
    Line.Layout.HAlign := alStart;
    if AProblem <> '' then
    begin
      Line := TLabel.Create(Root, AProblem);
      Line.ColorRole := crTextSecondary;
      Line.Layout.HAlign := alStart;
    end;
  end
  else
  begin
    Line := TLabel.Create(Root, AProject.Name + ' ' + AProject.Version + ' — ' +
      IntToStr(AProject.Modules.Count) + ' modules, ' +
      IntToStr(AProject.Libraries.Count) + ' external libraries');
    Line.Layout.HAlign := alStart;
    for I := 0 to AProject.Modules.Count - 1 do
    begin
      Line := TLabel.Create(Root, '  ' + AProject.Modules[I].Name + '  (' +
        ModuleKindName(AProject.Modules[I].Kind) + ')');
      Line.ColorRole := crTextSecondary;
      Line.Layout.HAlign := alStart;
    end;
  end;
  SetRoot(Root);
end;

end.
