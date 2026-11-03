{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ The build tool port (docs/plan.adoc, "Hexagonal structure").  Phase 0
  needs only Resolve; build goals and structured build events follow in
  Phase 2. }

unit hx.project.buildtool;

interface

uses
  SysUtils, hx.core.process, hx.project.model;

type
  EBuildToolError = class(Exception);

  IBuildTool = interface
    { The project described by AProjectFile with AProfiles active.  Raises
      EBuildToolError when the tool fails or its output cannot be read. }
    function Resolve(const AProjectFile: string; const AProfiles: TArgs): TProject;
    { Run a build goal ('compile', 'test', 'clean') for the project, or one
      module of it ('' for all); the output and exit code come back whole.
      Raises EBuildToolError when the tool cannot be started. }
    function RunGoal(const AProjectFile, AGoal, AModule: string; const AProfiles: TArgs): TProcessResult;
  end;

implementation

end.
