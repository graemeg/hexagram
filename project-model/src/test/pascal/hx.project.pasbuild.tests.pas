{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
unit hx.project.pasbuild.tests;

interface

uses
  SysUtils, blaise.testing, hx.core.process, hx.project.model, hx.project.resolve,
  hx.project.buildtool, hx.project.pasbuild, hx.project.fakes;

type
  TPasBuildToolTests = class(TTestCase)
  published
    procedure TestResolveRunsPasBuildForTheProjectFile;
    procedure TestResolvePassesActiveProfiles;
    procedure TestResolveReturnsTheParsedProject;
    procedure TestResolveFailureRaisesWithOutput;
    procedure TestCustomExecutable;
    procedure TestPassesTheBlaiseCompiler;
    procedure TestRunGoal;
  end;

implementation

const
  SingleJson: string = {$EMBEDSTR 'fixtures/single-with-artefacts.json'};

procedure TPasBuildToolTests.TestResolveRunsPasBuildForTheProjectFile;
var
  Runner: TFakeProcessRunner;
  Tool: IBuildTool;
begin
  Runner := TFakeProcessRunner.Create(0, SingleJson);
  Tool := TPasBuildTool.Create(Runner);
  Tool.Resolve('/work/probe/project.xml', Args([]));
  AssertEquals('pasbuild', Runner.LastExecutable);
  AssertEquals('resolve -f /work/probe/project.xml', Runner.LastArgs);
end;

procedure TPasBuildToolTests.TestResolvePassesActiveProfiles;
var
  Runner: TFakeProcessRunner;
  Tool: IBuildTool;
begin
  Runner := TFakeProcessRunner.Create(0, SingleJson);
  Tool := TPasBuildTool.Create(Runner);
  Tool.Resolve('/work/probe/project.xml', Args(['debug', 'release']));
  AssertEquals('resolve -f /work/probe/project.xml -p debug,release', Runner.LastArgs);
end;

procedure TPasBuildToolTests.TestResolveReturnsTheParsedProject;
var
  Tool: IBuildTool;
  P: TProject;
begin
  Tool := TPasBuildTool.Create(TFakeProcessRunner.Create(0, SingleJson));
  P := Tool.Resolve('/work/probe/project.xml', Args([]));
  AssertEquals('probe', P.Name);
  AssertEquals(11, P.Libraries.Count);
end;

procedure TPasBuildToolTests.TestResolveFailureRaisesWithOutput;
var
  Tool: IBuildTool;
  Msg: string;
begin
  Tool := TPasBuildTool.Create(TFakeProcessRunner.Create(1, '[ERROR] Module not found: x'));
  Msg := '';
  try
    Tool.Resolve('/work/probe/project.xml', Args([]));
  except
    on E: EBuildToolError do
      Msg := E.Message;
  end;
  AssertTrue('mentions the PasBuild error: ' + Msg, Pos('Module not found: x', Msg) >= 0);
end;

procedure TPasBuildToolTests.TestCustomExecutable;
var
  Runner: TFakeProcessRunner;
  Tool: IBuildTool;
begin
  Runner := TFakeProcessRunner.Create(0, SingleJson);
  Tool := TPasBuildTool.Create(Runner, '/opt/pasbuild/bin/pasbuild');
  Tool.Resolve('/work/probe/project.xml', Args([]));
  AssertEquals('/opt/pasbuild/bin/pasbuild', Runner.LastExecutable);
end;

procedure TPasBuildToolTests.TestPassesTheBlaiseCompiler;
var
  Runner: TFakeProcessRunner;
  Tool: IBuildTool;
begin
  { Installed artefacts are kept per compiler, so PasBuild must resolve for
    Blaise, not its default (FPC). }
  Runner := TFakeProcessRunner.Create(0, SingleJson);
  Tool := TPasBuildTool.Create(Runner, 'pasbuild', '/opt/blaise/bin/blaise');
  Tool.Resolve('/work/probe/project.xml', Args(['debug']));
  AssertEquals('resolve -f /work/probe/project.xml -p debug --compiler /opt/blaise/bin/blaise',
    Runner.LastArgs);
end;

procedure TPasBuildToolTests.TestRunGoal;
var
  Runner: TFakeProcessRunner;
  Tool: IBuildTool;
  R: TProcessResult;
begin
  Runner := TFakeProcessRunner.Create(1, '[ERROR] failed');
  Tool := TPasBuildTool.Create(Runner, 'pasbuild', '/b/blaise');
  R := Tool.RunGoal('/w/project.xml', 'compile', 'hexagram-ui', Args(['debug']));
  AssertEquals('compile -f /w/project.xml -m hexagram-ui -p debug --compiler /b/blaise', Runner.LastArgs);
  AssertEquals(1, R.ExitCode);
  AssertEquals('[ERROR] failed', R.Output);
  Tool.RunGoal('/w/project.xml', 'test', '', Args([]));
  AssertEquals('test -f /w/project.xml --compiler /b/blaise', Runner.LastArgs);
end;

initialization
  RegisterTest(TPasBuildToolTests);

end.
