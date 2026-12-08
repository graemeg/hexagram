{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Hexagram's main window (docs/plan.adoc, Phase 1): menu bar, a stripe of
  tool-window buttons, the Project tool window, the editor area, the Find
  tool window under it, and a status bar.  Every command is an action in
  the registry, bound by the active keymap and listed by Find Action. }

unit hx.ui.mainwindow;

interface

uses
  Classes, Generics.Collections, bui.core.geometry, bui.platform,
  bui.toolkit.widget, bui.toolkit.layouts,
  bui.widgets.basic, bui.widgets.controls, bui.widgets.containers, bui.widgets.menus, bui.widgets.dialogs, bui.widgets.views,
  hx.core.files, hx.core.keymap, hx.core.history, hx.core.search, hx.core.process,
  hx.project.model, hx.project.files, hx.project.session, hx.project.buildtool, hx.project.diagnostics,
  hx.project.runconfig, hx.project.checker, hx.core.breakpoints, hx.core.debugsession,
  hx.ui.actions, hx.ui.chooser, hx.ui.projecttree, hx.ui.editors, hx.ui.findpanel, hx.ui.buildpanel,
  hx.ui.runpanel, hx.ui.debugpanel, hx.ui.testpanel, hx.project.testrun, hx.ui.diskwatch, hx.ui.hierarchypanel,
  hx.lang.tree, hx.lang.parser, hx.lang.incremental, hx.lang.outline, hx.lang.queries, hx.lang.resolve, hx.lang.lexer, hx.lang.syntax, hx.ui.runconfigdialog,
  hx.core.settings, hx.ui.settingsdialog, bui.widgets.codeedit, bui.core.signals, hx.index.code, hx.index.store, hx.index.usages, hx.index.refresh, hx.core.fuzzy,
  hx.project.newfile, hx.ui.newelement;

type
  { Open a project in a window of its own (the composition root's job);
    False when it could not be opened. }
  TOpenProjectProc = reference to function(const AProjectFile: string): Boolean;

  TCheckDone = reference to procedure(const APath: string; AProblems: TList<TDiagnostic>);

  { Checks one file on a worker thread; ADone runs on the UI thread. }
  TCheckJob = class(TThread)
  private
    FChecker: ICodeChecker;
    FProject: TProject;
    FFiles: TList<TProjectFile>;
    FPath: string;
    FPlatform: IPlatform;
    FDone: TCheckDone;
    procedure Post(AProblems: TList<TDiagnostic>);
  protected
    procedure Execute; override;
  public
    constructor Create(AChecker: ICodeChecker; AProject: TProject; AFiles: TList<TProjectFile>;
      const APath: string; APlatform: IPlatform; ADone: TCheckDone);
  end;

  TIndexDone = reference to procedure(AIndex: TCodeIndex);

  { Builds the code index of a set of files on a worker thread; ADone runs
    on the UI thread with it. }
  TIndexJob = class(TThread)
  private
    FPaths: TList<string>;
    FFs: IFileSystem;
    FProjectDir: string;
    FCacheDir: string;
    FPlatform: IPlatform;
    FDone: TIndexDone;
  protected
    procedure Execute; override;
  public
    constructor Create(APaths: TList<string>; AFs: IFileSystem; const AProjectDir, ACacheDir: string;
      APlatform: IPlatform; ADone: TIndexDone);
  end;

  THexagramWindow = class(TWindow)
  private
    FProject: TProject;
    FFs: IFileSystem;
    FActions: TActionRegistry;
    FKeymap: TKeymap;
    FKeymapId: string;
    FDispatcher: TKeyDispatcher;
    FHistory: TNavigationHistory;
    FRecent: TRecentLocations;
    procedure ShowRecentLocations();
    { The outline behind the breadcrumbs, kept while the tree is the same. }
    FCrumbTree: TGreen;
    FCrumbItems: TList<TOutlineItem>;
    function CrumbsAt(ADoc: TEditorDoc): TList<TCrumb>;
    function Breadcrumb(ADoc: TEditorDoc): string;
    procedure ShowNavigationBar();
    FFiles: TList<TProjectFile>;
    FMenuItems: TList<TMenuItem>;
    FMenuActions: TList<string>;
    FKeymapItems: TList<TMenuItem>;
    FCatchItem: TMenuItem;
    FSide: TSplitter;
    FProjectPage, FStructurePage: TVBox;
    FStructure: TTreeView;
    FStructureButton: TToolButton;
    procedure ShowSidePage(APage: Int);
    procedure ToggleStructure();
    procedure RefreshStructure();
    FWork: TSplitter;
    FTree: TProjectTree;
    FEditors: TEditorArea;
    FFind: TFindPanel;
    FStatus: TStatusBar;
    FProjectButton, FFindButton, FBuildButton, FRunButton, FDebugButton, FTestsButton: TToolButton;
    FBottom: TTabControl;
    FBuild: TBuildPanel;
    FBuildTool: IBuildTool;
    FBuildJob: TBuildJob;
    FRun: TRunPanel;
    FLastRun: string;
    FDebug: TDebugPanel;
    FTests: TTestPanel;
    FHierarchy: THierarchyPanel;
    procedure ShowCallHierarchy();
    function CallersAt(const APath: string; AOffset: Int): TList<TCaller>;
    FBreakpoints: TBreakpoints;
    procedure RunAllTests();
    procedure OpenTest(const AOutcome: TRunnerOutcome);
    FExecPath: string;
    FExecLine: Int;
    { Inline values: the file showing them; hover values: answers by stop
      and expression, and the ones asked for. }
    FNotesPath: string;
    FHoverValues: TDictionary<string, string>;
    FHoverAsked: TList<string>;
    procedure RefreshInlineValues();
    function HoverValue(const APath: string; const APos: TCodePos; var AFrom, ATo: Int): string;
    FOnOpenProject: TOpenProjectProc;
    FSettings: TIdeSettings;
    FSettingsPath: string;
    { The window's frame when last normal (not maximised), kept for the
      session while it is maximised. }
    FNormalFrame: TRectF;
    FHasNormalFrame: Boolean;
    FProjectSwitch, FConfigButton, FToolBuild, FToolRun, FToolDebug, FToolStop, FToolSettings: TToolButton;
    procedure BuildToolBar(ARoot: TWidget);
    procedure UpdateToolBar();
    function ToolTip(const AText, AActionId: string): string;
    function SelectConfigAction(const AName: string): TProc;
    function OpenRecentAction(const AFile: string): TProc;
    function KeymapAction(const AId: string): TProc;
    function ProjectFileName(): string;
    function AskWhereToOpen(const AFile: string): TDialog;
    procedure OpenProjectIn(const AFile: string; AReplace: Boolean);
    procedure SaveIdeSettings();
    procedure ApplyAppearance();
    FChecker: ICodeChecker;
    FToolchainDirs: TList<string>;
    FIndexCacheDir: string;
    function InToolchain(const APath: string): Boolean;
    FWatcher: IFileWatcher;
    FDiskWatch: TDiskWatch;
    procedure SetWatcher(AValue: IFileWatcher);
    FCheckJob: TThread;
    FIndex: TCodeIndex;
    FIndexJob: TThread;
    { Keeps the index current with changes on disk, once both the index
      and the watcher are there; events before that wait in FDiskPending. }
    FRefresh: TIndexRefresh;
    FDiskPending: TList<TFileEvent>;
    procedure StartRefresh();
    procedure DiskChanged(const AEvent: TFileEvent);
    { The directory New creates in: the Project tree's row when the tree
      has the focus, else the active file's directory, else the project's. }
    function NewTargetDir(AFromTree: Boolean): string;
    procedure CreateElement(AKind: TNewKind; const ADir, APath: string);
    function IndexPaths(): TList<string>;
    procedure IndexReady(AIndex: TCodeIndex);
    function SymbolItems(const APattern: string; ATypesOnly: Boolean): TChooserItems;
    procedure FindUsagesAtCaret();
    procedure GoToSuperMethod();
    procedure ShowTypeHierarchy();
    procedure ShowUsagesAtCaret();
    function UsagesAtCaret(out AName: string): TList<TSearchHit>;
    FCheckAgain: string;
    FProblems: TList<TDiagnostic>;
    { Syntax errors from the language engine, per path, as offsets. }
    FSyntaxErrors: TDictionary<string, TList<TSyntaxError>>;
    FSyntaxTimer: TTimerId;
    FSyntaxPending: Boolean;
    FUsageTimer: TTimerId;
    FUsagePending: Boolean;
    { The document version the caret last moved at, to tell typing from
      moving; while typing, the work on the tree waits for the pause. }
    FCaretPath: string;
    FCaretVersion: Int64;
    FTreeDeferred: Boolean;
    procedure CaretMoved();
    procedure ScheduleUsageMarks();
    procedure UpdateUsageMarks();
    FSyntaxPath: string;
    { Extend Selection's steps, to shrink back along: start/end pairs, and
      the selection the last step made. }
    FSelSteps: TList<Int>;
    FSelPath: string;
    FSelLastStart, FSelLastEnd: Int;
    { Each Pascal editor's tree, the document version it was made at, and
      the edits since then as one (hx.lang.incremental), so the next tree
      re-parses only the block or declaration that changed. }
    FTrees: TDictionary<string, TGreen>;
    FTreeVersions: TDictionary<string, Int64>;
    FTreeEdits: TDictionary<string, TPendingEdit>;
    { The document version the last merged edit made. }
    FTreeSeen: TDictionary<string, Int64>;
    FTreeLinks: TDictionary<string, TConnection>;
    FTreeDocs: TDictionary<string, TTextDocument>;
    FFullParses: Int;
    FTreeBuilds: Int;
    function TreeOf(ADoc: TEditorDoc): TGreen;
    function GoToIndexedDeclaration(ADoc: TEditorDoc): Boolean;
    { APath's text: its editor's when open, else the file's. }
    function SourceText(const APath: string; out AText: string): Boolean;
    procedure GoToImplementation();
    procedure TrackEdits(ADoc: TEditorDoc);
    procedure TextEdited(const APath: string; const AChange: TTextChange);
    procedure UpdatePairMarks();
    procedure ScheduleSyntaxCheck(const APath: string);
    procedure CheckSyntax(const APath: string);
    procedure GrowSelection();
    procedure NarrowSelection();
    procedure CommentLines();
    procedure CommentBlock();
    procedure UpdateFolds(ADoc: TEditorDoc);
    procedure FoldAtCaret(AFold: Boolean);
    procedure FoldEverything(AFold: Boolean);
    procedure GoToCounterpart();
    procedure GoToDeclaration();
    { A used unit's source, by unit name: an open editor's text, else the file. }
    function UnitSource(const AUnitName: string; out APath, AText: string): Boolean;
    procedure CheckFile(const APath: string);
    procedure ShowProblems(const APath: string; AProblems: TList<TDiagnostic>);
    procedure ApplyProblems(ADoc: TEditorDoc);
    procedure ToggleBreakpoint(const APath: string; ALine: Int);
    procedure RefreshDecorations(const APath: string);
    function ResolveSource(const APath: string): string;
    procedure DebugConfig(AConfig: TRunConfig);
    procedure DebugLast();
    procedure ChooseDebugConfig();
    procedure ShowFrame(AIndex: Int);
    procedure ClearExecutionPoint();
    procedure ShowBottom(APage: Int);
    function RunConfigs(): TRunConfigs;
    procedure RunConfig(AConfig: TRunConfig);
    procedure RunLast();
    procedure ChooseRunConfig();
    procedure ShowBuildFailure(const AResult: TProcessResult);
    procedure ToggleBottom(APage: Int);
    procedure RunBuild(const AGoal, ATitle: string);
    procedure RegisterActions();
    function SelectionPattern(): string;
    procedure FindInFile(AReplace: Boolean);
    procedure FindAgain(AForward: Boolean);
    procedure FocusEditor();
    procedure BuildMenus(ABar: TMenuBar);
    function MenuAction(AMenu: TMenu; const AId: string): TMenuItem;
    procedure RefreshShortcuts();
    procedure UseKeymap(const AId: string);
    procedure UpdateStatus();
    procedure UpdateToolButtons();
    function CurrentLocation(out ALocation: TLocation): Boolean;
    procedure Jump(const APath: string; ALine, ACol: Int);
    function FileItems(const APattern: string): TChooserItems;
    function StructureItems(const APattern: string): TChooserItems;
    procedure JumpToOffset(AOffset: Int);
    function ActionItems(const APattern: string): TChooserItems;
    procedure ShowChooser(const ATitle, APlaceholder: string; AProvider: TChooserProvider);
    procedure ToggleProject();
    procedure ToggleFind();
    procedure GoToLine();
    procedure RunToCursor();
    procedure RestoreSession();
  public
    { Full parses of a Pascal editor's text, for tests (typing re-parses
      incrementally). }
    property FullParseCount: Int read FFullParses;
    { Trees built for edited text, incrementally or in full. }
    property TreeBuildCount: Int read FTreeBuilds;
    { ABuildTool may be nil (no builds), ALauncher nil (nothing runs). }
    { ADebugAdapter: the debug adapter program (pdr-dap). }
    constructor Create(AApp: TApplication; AProject: TProject; AFs: IFileSystem; ABuildTool: IBuildTool;
      ALauncher: IProcessLauncher; const ADebugAdapter, AKeymapId: string);
    { True while a build goal runs. }
    function BuildRunning(): Boolean;
    property BuildPanel: TBuildPanel read FBuild;
    property RunPanel: TRunPanel read FRun;
    property DebugPanel: TDebugPanel read FDebug;
    property TestPanel: TTestPanel read FTests;
    property Breakpoints: TBreakpoints read FBreakpoints;
    { Checks files as they are saved; nil for none. }
    property Checker: ICodeChecker read FChecker write FChecker;
    { Where the compiler finds units on its own (its stdlib and RTL): Go to
      Declaration looks there after the project, and opens them read-only. }
    property ToolchainDirs: TList<string> read FToolchainDirs write FToolchainDirs;
    { Where the shared index stores are kept (hx.index.store); '' keeps the
      index in memory only. }
    property IndexCacheDir: string read FIndexCacheDir write FIndexCacheDir;
    { Index the project, its libraries and the toolchain's units for Go to
      Class and Go to Symbol: on a worker thread, or here and now (tests). }
    procedure StartIndexing(ABackground: Boolean = True);
    { True while the index is being built in the background. }
    function Indexing(): Boolean;
    { The project's files (Go to File, Find in Files). }
    function FilePaths(): TList<string>;
    { Stops the background work (indexing, the file watcher) and waits for
      it.  Called before the program ends: units are finalised while a
      thread still running would use them. }
    procedure StopBackgroundWork();
    property CodeIndex: TCodeIndex read FIndex;
    { The Structure tool window (Alt+7): the active file's declarations. }
    property Structure: TTreeView read FStructure;
    function StructureVisible(): Boolean;
    function StructureText(): string;
    { Called with the project file the user chose (File > Open Project). }
    property OnOpenProject: TOpenProjectProc read FOnOpenProject write FOnOpenProject;
    { Open AFile (a project.xml, or a directory holding one) through
      OnOpenProject, in this window or a new one as Settings say; when
      they say to ask, the dialog asking (else nil). }
    function OpenProject(const AFile: string): TDialog;
    { The IDE-wide settings, shared by every window, and where they are
      saved ('' for nowhere); records this project as the most recent. }
    procedure UseSettings(ASettings: TIdeSettings; const APath: string);
    property Settings: TIdeSettings read FSettings;
    { The main toolbar's project switcher and run configuration. }
    property ProjectSwitcher: TToolButton read FProjectSwitch;
    property RunConfigButton: TToolButton read FConfigButton;
    function ShowProjectMenu(): TMenuPopup;
    function ShowRunConfigMenu(): TMenuPopup;
    function ShowSettingsMenu(): TMenuPopup;
    function ShowSettings(): TSettingsDialog;
    { The run configuration Run and Debug use. }
    function SelectedRunConfig(): string;
    procedure SelectRunConfig(const AName: string);
    { The Run/Debug Configurations dialog, the last run one selected. }
    function EditRunConfigs(): TRunConfigDialog;
    { Ask for a project file, then open it. }
    procedure ChooseProject();
    { Open any file, in the project or not: the dialog starts beside the
      active file, else in the project directory. }
    function ChooseFile(): TFileDialog;
    procedure OpenFile(const APath: string);
    { Watch open files for changes made outside the IDE (a worker thread;
      stopped when the window closes). }
    property Watcher: IFileWatcher read FWatcher write SetWatcher;
    function StatusText(AIndex: Int): string;
    function GetBottomHeight(): Float32;
    procedure SetBottomHeight(AValue: Float32);
    procedure StoreSession();
    { The bottom tool window shown (its page), or -1. }
    function BottomToolWindow(): Int;
    { The bottom tool windows' height. }
    property BottomHeight: Float32 read GetBottomHeight write SetBottomHeight;
    { Run action AId as its key or menu item would; False when unknown. }
    function RunAction(const AId: string): Boolean;
    { Ask for the condition of the breakpoint at the caret (setting one
      there); nil without an editor. }
    function EditBreakpointCondition(): TInputDialog;
    { Ask for an expression to watch while debugging. }
    function NewWatch(): TInputDialog;
    { New: the kinds that can be created in ADir, as a menu at the Project
      tree's current row when it has the focus, else over the editors. }
    function ShowNewMenu(const ADir: string): TMenuPopup;
    { The Project tree's context menu for ARow (-1: below the rows); nil
      in External Libraries. }
    function ShowTreeMenu(ARow: Int): TMenuPopup;
    { Ask for the name of a new AKind in ADir; once it is allowed, create
      it, select it in the Project tree and open it. }
    function NewElement(AKind: TNewKind; const ADir: string): TNewElementDialog;
    property Actions: TActionRegistry read FActions;
    property Editors: TEditorArea read FEditors;
    property Tree: TProjectTree read FTree;
    property FindPanel: TFindPanel read FFind;
    property Hierarchy: THierarchyPanel read FHierarchy;
    property History: TNavigationHistory read FHistory;
    property KeymapId: string read FKeymapId;
  end;

implementation

uses
  StrUtils, SysUtils,
  bui.core.colour, bui.toolkit.types, bui.toolkit.theme, bui.toolkit.theme.highcontrast,
  DateUtils,
  hx.core.paths, hx.core.keys, hx.core.text, hx.core.comments, hx.ui.icons, hx.ui.keyboard,
  bui.widgets.about, hx.ui.aboutdialog, hx.core.version;

type
  TMainToolBar = class(TToolBar)
  protected
    procedure Describe(ANode: TSemanticNode); override;
  end;

constructor TCheckJob.Create(AChecker: ICodeChecker; AProject: TProject; AFiles: TList<TProjectFile>;
  const APath: string; APlatform: IPlatform; ADone: TCheckDone);
begin
  FChecker := AChecker;
  FProject := AProject;
  FFiles := AFiles;
  FPath := APath;
  FPlatform := APlatform;
  FDone := ADone;
  inherited Create(False);
end;

procedure TCheckJob.Post(AProblems: TList<TDiagnostic>);
var
  Done: TCheckDone;
  Path: string;
begin
  Done := FDone;
  Path := FPath;
  FPlatform.InvokeLater(procedure () begin Done(Path, AProblems); end);
end;

procedure TCheckJob.Execute;
var
  Found: TList<TDiagnostic>;
begin
  try
    Found := FChecker.Check(FProject, FFiles, FPath);
  except
    on E: Exception do
      Found := TList<TDiagnostic>.Create();
  end;
  Post(Found);
end;

constructor TIndexJob.Create(APaths: TList<string>; AFs: IFileSystem; const AProjectDir, ACacheDir: string;
  APlatform: IPlatform; ADone: TIndexDone);
begin
  FPaths := APaths;
  FFs := AFs;
  FProjectDir := AProjectDir;
  FCacheDir := ACacheDir;
  FPlatform := APlatform;
  FDone := ADone;
  inherited Create(False);
end;

procedure TIndexJob.Execute;
var
  X: TCodeIndex;
  Done: TIndexDone;
begin
  X := BuildIndex(FPaths, FFs, FProjectDir, FCacheDir,
    function (): Boolean
    begin
      Result := Self.Terminated;
    end);
  { Stopped (the window is closing): a partial index is not installed. }
  if Terminated then
    Exit;
  Done := FDone;
  FPlatform.InvokeLater(procedure () begin Done(X); end);
end;

function IsPascalSource(const APath: string): Boolean;
begin
  Result := EndsStr('.pas', LowerCase(APath)) or EndsStr('.pp', LowerCase(APath));
end;

function IsWordByte(B: Int): Boolean;
begin
  Result := ((B >= 48) and (B <= 57)) or ((B >= 65) and (B <= 90)) or ((B >= 97) and (B <= 122)) or
    (B = 95) or (B >= 128);
end;

constructor THexagramWindow.Create(AApp: TApplication; AProject: TProject; AFs: IFileSystem;
  ABuildTool: IBuildTool; ALauncher: IProcessLauncher; const ADebugAdapter, AKeymapId: string);
var
  Root, Left: TVBox;
  Body: THBox;
  Stripe: TVBox;
  Bar: TMenuBar;
  Head: TLabel;
  Spacer: TWidget;
begin
  inherited Create(AApp, AProject.Name + ' — Hexagram', 1280, 800);
  { Dark mode or increased contrast switched in the system's settings. }
  AApp.SettingsChanged.Connect(procedure [Weak Self] (ASettings: TSystemSettings)
    begin
      if Self <> nil then
        Self.ApplyAppearance();
    end);
  FProject := AProject;
  FFs := AFs;
  FBuildTool := ABuildTool;
  FActions := TActionRegistry.Create();
  FHistory := TNavigationHistory.Create();
  FRecent := TRecentLocations.Create();
  FMenuItems := TList<TMenuItem>.Create();
  FMenuActions := TList<string>.Create();
  FKeymapItems := TList<TMenuItem>.Create();
  FFiles := CollectProjectFiles(AProject, AFs);
  FToolchainDirs := TList<string>.Create();
  FBreakpoints := TBreakpoints.Create();
  FExecLine := -1;
  FHoverValues := TDictionary<string, string>.Create();
  FHoverAsked := TList<string>.Create();
  FProblems := TList<TDiagnostic>.Create();

  FSettings := TIdeSettings.Create();
  Root := TVBox.Create(nil);
  Bar := TMenuBar.Create(Root);
  BuildToolBar(Root);

  Body := THBox.Create(Root);
  Body.Layout.Stretch := 1;
  Stripe := TVBox.Create(Body);
  Stripe.Padding := TInsets.Uniform(4);
  Stripe.Spacing := 4;
  FProjectButton := TToolButton.Create(Stripe, 'Project');
  FProjectButton.Icon := Icon('project');
  FProjectButton.IconOnly := True;
  FProjectButton.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ToggleProject(); end);
  FStructureButton := TToolButton.Create(Stripe, 'Structure');
  FStructureButton.Icon := Icon('structure');
  FStructureButton.IconOnly := True;
  FStructureButton.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ToggleStructure(); end);
  Spacer := TWidget.Create(Stripe);
  Spacer.Layout.Stretch := 1;
  FFindButton := TToolButton.Create(Stripe, 'Find');
  FFindButton.Icon := Icon('find');
  FFindButton.IconOnly := True;
  FFindButton.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ToggleFind(); end);
  FBuildButton := TToolButton.Create(Stripe, 'Build');
  FBuildButton.Icon := Icon('build');
  FBuildButton.IconOnly := True;
  FBuildButton.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ToggleBottom(1); end);
  FRunButton := TToolButton.Create(Stripe, 'Run');
  FRunButton.Icon := Icon('run');
  FRunButton.IconOnly := True;
  FRunButton.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ToggleBottom(2); end);
  FDebugButton := TToolButton.Create(Stripe, 'Debug');
  FDebugButton.Icon := Icon('debug');
  FDebugButton.IconOnly := True;
  FDebugButton.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ToggleBottom(3); end);
  FTestsButton := TToolButton.Create(Stripe, 'Tests');
  FTestsButton.Icon := Icon('testRoot');
  FTestsButton.IconOnly := True;
  FTestsButton.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ToggleBottom(4); end);

  FSide := TSplitter.Create(Body, orHorizontal);
  FSide.AccessibleName := 'Project divider';
  FSide.Position := 280;
  FSide.Layout.Stretch := 1;
  Left := TVBox.Create(FSide);
  FProjectPage := TVBox.Create(Left);
  FProjectPage.Layout.Stretch := 1;
  Head := TLabel.Create(FProjectPage, 'Project');
  Head.TextStyle := tsBodyStrong;
  Head.Layout.HAlign := alStart;
  FTree := TProjectTree.Create(FProjectPage, AProject, AFs);
  FTree.Layout.Stretch := 1;
  FStructurePage := TVBox.Create(Left);
  FStructurePage.Layout.Stretch := 1;
  FStructurePage.Visible := False;
  Head := TLabel.Create(FStructurePage, 'Structure');
  Head.TextStyle := tsBodyStrong;
  Head.Layout.HAlign := alStart;
  FStructure := TTreeView.Create(FStructurePage);
  FStructure.AccessibleName := 'Structure';
  FStructure.Layout.Stretch := 1;
  FStructure.Activated.Connect(procedure [Weak Self] (ARow: Int)
    var
      It: TTreeItem;
    begin
      if Self = nil then
        Exit;
      It := Self.FStructure.ItemAt(ARow);
      if (It <> nil) and (It.Data is TStructureEntry) then
        Self.JumpToOffset(TStructureEntry(It.Data).Offset);
    end);

  FWork := TSplitter.Create(FSide, orVertical);
  FWork.AccessibleName := 'Tool window divider';
  FWork.KeepSecondPaneSize := True;
  FWork.Position := 520;
  FEditors := TEditorArea.Create(FWork, AFs,
    function [Weak Self] (const APath: string; out ABanner: string): Boolean
    var
      Owner: string;
      I: Int;
    begin
      Result := IsLibraryPath(AProject, APath);
      ABanner := '';
      if not Result and (Self <> nil) and Self.InToolchain(APath) then
      begin
        ABanner := 'Blaise toolchain';
        Exit(True);
      end;
      if Result then
      begin
        Owner := OwnerOf(AProject, APath);
        ABanner := Owner;
        for I := 0 to AProject.Libraries.Count - 1 do
          if AProject.Libraries[I].Name = Owner then
            ABanner := Owner + ' ' + AProject.Libraries[I].Version;
      end;
    end);
  FBottom := TTabControl.Create(FWork);
  FFind := TFindPanel.Create(nil, AFs,
    function [Weak Self] (): TList<string>
    begin
      if Self = nil then
        Result := TList<string>.Create()
      else
        Result := Self.FilePaths();
    end,
    function [Weak Self] (const APath: string; out AText: string): Boolean
    begin
      Result := (Self <> nil) and Self.FEditors.OverlayText(APath, AText);
    end);
  FBottom.AddTab('Find', FFind);
  FBuild := TBuildPanel.Create(nil);
  FBottom.AddTab('Build', FBuild);
  FRun := TRunPanel.Create(nil, ABuildTool, ALauncher, AProject.ProjectFile);
  FBottom.AddTab('Run', FRun);
  FRun.BuildFailed.Connect(procedure [Weak Self] (AResult: TProcessResult)
    begin
      if Self <> nil then Self.ShowBuildFailure(AResult);
    end);
  FDebug := TDebugPanel.Create(nil, ABuildTool, ALauncher, AProject.ProjectFile, ADebugAdapter, FBreakpoints);
  FBottom.AddTab('Debug', FDebug);
  FDebug.BuildFailed.Connect(procedure [Weak Self] (AResult: TProcessResult)
    begin
      if Self <> nil then Self.ShowBuildFailure(AResult);
    end);
  FDebug.FrameSelected.Connect(procedure [Weak Self] (AIndex: Int)
    begin
      if Self <> nil then Self.ShowFrame(AIndex);
    end);
  FDebug.Resumed.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ClearExecutionPoint();
    end);
  FDebug.Changed.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then Self.RefreshInlineValues();
    end);
  FTests := TTestPanel.Create(nil, ABuildTool, ALauncher, AProject.ProjectFile);
  FBottom.AddTab('Tests', FTests);
  FHierarchy := THierarchyPanel.Create(nil,
    function [Weak Self] (const APath: string; AOffset: Int): TList<TCaller>
    begin
      if Self = nil then
        Result := TList<TCaller>.Create()
      else
        Result := Self.CallersAt(APath, AOffset);
    end);
  FBottom.AddTab('Hierarchy', FHierarchy);
  FHierarchy.CallActivated.Connect(procedure [Weak Self] (AHit: TSearchHit)
    begin
      if Self <> nil then
        Self.Jump(AHit.Path, AHit.Line, AHit.Col);
    end);
  FTests.BuildFailed.Connect(procedure [Weak Self] (AResult: TProcessResult)
    begin
      if Self <> nil then Self.ShowBuildFailure(AResult);
    end);
  FTests.TestActivated.Connect(procedure [Weak Self] (AOutcome: TRunnerOutcome)
    begin
      if Self <> nil then Self.OpenTest(AOutcome);
    end);
  FBottom.CurrentChanged.Connect(procedure [Weak Self] (AIndex: Int)
    begin
      if Self <> nil then Self.UpdateToolButtons();
    end);
  FWork.Collapsed := scSecond;
  FBuild.ProblemActivated.Connect(procedure [Weak Self] (AProblem: TDiagnostic)
    begin
      if (Self <> nil) and (AProblem.Path <> '') then
        Self.Jump(AProblem.Path, AProblem.Line, AProblem.Col);
    end);

  FStatus := TStatusBar.Create(Root, 3);

  FTree.FileActivated.Connect(procedure [Weak Self] (APath: string)
    begin
      if Self <> nil then Self.Jump(APath, -1, 0);
    end);
  FTree.ContextRequested.Connect(procedure [Weak Self] (ARow: Int)
    begin
      if Self <> nil then Self.ShowTreeMenu(ARow);
    end);
  FFind.HitActivated.Connect(procedure [Weak Self] (AHit: TSearchHit)
    var
      D: TEditorDoc;
    begin
      if Self = nil then
        Exit;
      Self.Jump(AHit.Path, AHit.Line, AHit.Col);
      D := Self.FEditors.Active();
      if D <> nil then
        D.Editor.SetSelection(CodePos(AHit.Line, AHit.Col), CodePos(AHit.Line, AHit.Col + AHit.Length));
    end);
  FEditors.CaretMoved.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.CaretMoved();
    end);
  FEditors.ActiveChanged.Connect(procedure [Weak Self] ()
    begin
      if Self = nil then
        Exit;
      Self.UpdateStatus();
      Self.RefreshStructure();
      if (Self.FEditors.Active() <> nil) and (Self.FEditors.Active().Editor.FoldRegionCount() = 0) then
        Self.UpdateFolds(Self.FEditors.Active());
    end);
  FEditors.ActiveChanged.Connect(procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.FEditors.Active() <> nil) then
        Self.RefreshDecorations(Self.FEditors.Active().Path);
    end);
  FSyntaxErrors := TDictionary<string, TList<TSyntaxError>>.Create();
  FTrees := TDictionary<string, TGreen>.Create();
  FTreeVersions := TDictionary<string, Int64>.Create();
  FTreeEdits := TDictionary<string, TPendingEdit>.Create();
  FTreeSeen := TDictionary<string, Int64>.Create();
  FTreeLinks := TDictionary<string, TConnection>.Create();
  FTreeDocs := TDictionary<string, TTextDocument>.Create();
  FSelSteps := TList<Int>.Create();
  FEditors.Edited.Connect(procedure [Weak Self] (APath: string)
    begin
      if Self <> nil then
        Self.ScheduleSyntaxCheck(APath);
    end);
  FEditors.Saved.Connect(procedure [Weak Self] (APath: string)
    begin
      if Self <> nil then Self.CheckFile(APath);
    end);
  FEditors.OnGutter := procedure [Weak Self] (const APath: string; ALine: Int)
    begin
      if Self <> nil then Self.ToggleBreakpoint(APath, ALine);
    end;

  RegisterActions();
  FDispatcher := TKeyDispatcher.Create(nil);
  UseKeymap(AKeymapId);
  BuildMenus(Bar);
  RefreshShortcuts();
  InstallKeymap(Self, FDispatcher, FActions);
  SetRoot(Root);
  Closed.Connect(procedure [Weak Self] ()
    begin
      if Self = nil then
        Exit;
      Self.StoreSession();
      if Self.FDiskWatch <> nil then
        Self.FDiskWatch.Stop();
    end);
  RestoreSession();
  UpdateToolButtons();
  UpdateToolBar();
  UpdateStatus();
end;

function THexagramWindow.FilePaths(): TList<string>;
var
  I: Int;
begin
  Result := TList<string>.Create();
  for I := 0 to FFiles.Count - 1 do
    Result.Add(FFiles[I].Path);
end;

function THexagramWindow.CurrentLocation(out ALocation: TLocation): Boolean;
var
  D: TEditorDoc;
begin
  D := FEditors.Active();
  Result := D <> nil;
  if Result then
    ALocation := Location(D.Path, D.Editor.Caret.Line, D.Editor.Caret.Col);
end;

procedure THexagramWindow.Jump(const APath: string; ALine, ACol: Int);
var
  L: TLocation;
begin
  if CurrentLocation(L) then
  begin
    FHistory.Remember(L);
    FRecent.Visit(L);
  end;
  FEditors.Open(APath, ALine, ACol);
  if CurrentLocation(L) then
    FRecent.Visit(L);
end;

{ The caret's breadcrumbs, as the status bar shows them. }
function THexagramWindow.Breadcrumb(ADoc: TEditorDoc): string;
var
  C: TCrumb;
begin
  Result := OwnerOf(FProject, ADoc.Path);
  if not IsPascalPath(ADoc.Path) then
    Exit(Result + ' › ' + BaseName(ADoc.Path));
  for C in CrumbsAt(ADoc) do
    Result := Result + ' › ' + C.Text;
end;

function THexagramWindow.CrumbsAt(ADoc: TEditorDoc): TList<TCrumb>;
var
  T: TGreen;
begin
  T := TreeOf(ADoc);
  if (T <> FCrumbTree) or (FCrumbItems = nil) then
  begin
    FCrumbTree := T;
    FCrumbItems := Outline(T);
  end;
  Result := Breadcrumbs(T, FCrumbItems, OffsetOfPos(ADoc.Editor, ADoc.Editor.Caret));
end;

{ Alt+Home: the breadcrumbs as a popup; the module selects the file in
  the Project tool window, any other step goes to its declaration. }
procedure THexagramWindow.ShowNavigationBar();
var
  D: TEditorDoc;
  Items: TChooserItems;
  It: TChooserItem;
  C: TCrumb;
begin
  D := FEditors.Active();
  if (D = nil) or not IsPascalPath(D.Path) then
    Exit;
  Items := TChooserItems.Create();
  SetLength(It.Positions, 0);
  It.Text := OwnerOf(FProject, D.Path);
  It.Detail := 'module';
  It.Key := 'action:navigate.selectIn';
  It.Icon := Icon('module');
  Items.Add(It);
  for C in CrumbsAt(D) do
  begin
    It.Text := C.Text;
    It.Detail := '';
    It.Key := 'offset:' + IntToStr(C.Offset);
    It.Icon := Icon('class');
    Items.Add(It);
  end;
  ShowChooser('Navigation Bar', '',
    function (const APattern: string): TChooserItems
    var
      X: TChooserItem;
    begin
      Result := TChooserItems.Create();
      for X in Items do
        if (APattern = '') or (Pos(LowerCase(APattern), LowerCase(X.Text)) >= 0) then
          Result.Add(X);
    end);
end;

procedure THexagramWindow.UpdateStatus();
var
  D: TEditorDoc;
  Msg: string;
begin
  D := FEditors.Active();
  if D = nil then
  begin
    FStatus.SetField(0, FProject.Name);
    FStatus.SetField(1, '');
  end
  else
  begin
    if D.Editor.ProblemAt(D.Editor.Caret, Msg) then
      FStatus.SetField(0, Msg)
    else
      FStatus.SetField(0, Breadcrumb(D));
    FStatus.SetField(1, IntToStr(D.Editor.Caret.Line + 1) + ':' + IntToStr(D.Editor.Caret.Col + 1));
  end;
  FStatus.SetField(2, FKeymap.Name);
end;

function THexagramWindow.StatusText(AIndex: Int): string;
begin
  Result := FStatus.Field(AIndex);
end;

{ Check a saved Pascal file on a worker thread; a save during a check
  checks again when it is done. }
procedure THexagramWindow.CheckFile(const APath: string);
begin
  if (FChecker = nil) or not (EndsStr('.pas', LowerCase(APath)) or EndsStr('.pp', LowerCase(APath)) or
    EndsStr('.inc', LowerCase(APath))) then
    Exit;
  if FCheckJob <> nil then
  begin
    FCheckAgain := APath;
    Exit;
  end;
  FCheckJob := TCheckJob.Create(FChecker, FProject, FFiles, APath, Backend(),
    procedure [Weak Self] (const APath: string; AProblems: TList<TDiagnostic>)
    begin
      if Self <> nil then Self.ShowProblems(APath, AProblems);
    end);
end;

procedure THexagramWindow.ShowProblems(const APath: string; AProblems: TList<TDiagnostic>);
var
  I, Errors: Int;
  Again: string;
  D: TEditorDoc;
begin
  if FCheckJob <> nil then
  begin
    FCheckJob.WaitFor();
    FCheckJob := nil;
  end;
  { The problems found for APath replace those it had. }
  for I := FProblems.Count - 1 downto 0 do
    if FProblems[I].Path = APath then
      FProblems.Delete(I);
  Errors := 0;
  for I := 0 to AProblems.Count - 1 do
  begin
    if AProblems[I].Path = '' then
      Continue;
    FProblems.Add(AProblems[I]);
    if AProblems[I].Severity = dsError then
      Errors := Errors + 1;
  end;
  for I := 0 to FEditors.DocCount() - 1 do
    ApplyProblems(FEditors.Doc(I));
  D := FEditors.Active();
  if (AProblems.Count > 0) and (D <> nil) and not D.Editor.ProblemAt(D.Editor.Caret, Again) then
  begin
    if AProblems[0].Path <> '' then
      FStatus.SetField(0, BaseName(AProblems[0].Path) + ':' + IntToStr(AProblems[0].Line + 1) + ': ' +
        AProblems[0].Message)
    else
      FStatus.SetField(0, AProblems[0].Message);
  end;
  Again := FCheckAgain;
  FCheckAgain := '';
  if Again <> '' then
    CheckFile(Again);
end;

{ The line and column of byte AOffset of AText. }
function PosOfOffset(const AText: string; AOffset: Int): TCodePos;
var
  I: Int;
begin
  Result := CodePos(0, 0);
  for I := 0 to AOffset - 1 do
    if I >= Length(AText) then
      Break
    else if AText[I] = 10 then
      Result := CodePos(Result.Line + 1, 0)
    else
      Result.Col := Result.Col + 1;
end;

function OffsetOfPos(AEditor: TCodeEditor; const APos: TCodePos): Int;
var
  I: Int;
begin
  Result := 0;
  for I := 0 to APos.Line - 1 do
    Result := Result + Length(AEditor.Line(I)) + 1;
  Result := Result + APos.Col;
end;

function IsPascalPath(const APath: string): Boolean;
var
  L: string;
begin
  L := LowerCase(APath);
  Result := EndsStr('.pas', L) or EndsStr('.pp', L) or EndsStr('.lpr', L) or EndsStr('.inc', L);
end;

function THexagramWindow.TreeOf(ADoc: TEditorDoc): TGreen;
var
  V: Int64;
  E: TPendingEdit;
begin
  TrackEdits(ADoc);
  if FTrees.TryGetValue(ADoc.Path, Result) and FTreeVersions.TryGetValue(ADoc.Path, V) then
  begin
    if V = ADoc.Editor.Document.Version then
      Exit;
    if FTreeEdits.TryGetValue(ADoc.Path, E) and E.Valid then
    begin
      Result := Reparse(Result, ADoc.Editor.Text, E.Start, E.OldLength, E.NewLength).Tree;
      if Result.Width <> Length(ADoc.Editor.Text) then
        Result := nil;
    end
    else
      Result := nil;
  end;
  if Result = nil then
  begin
    Result := Parse(ADoc.Editor.Text);
    FFullParses := FFullParses + 1;
  end;
  FTreeBuilds := FTreeBuilds + 1;
  FTrees[ADoc.Path] := Result;
  FTreeVersions[ADoc.Path] := ADoc.Editor.Document.Version;
  FTreeSeen[ADoc.Path] := ADoc.Editor.Document.Version;
  FTreeEdits[ADoc.Path] := NoEdit();
end;

{ Listen to a Pascal editor's document once, to know each edit's range. }
procedure THexagramWindow.TrackEdits(ADoc: TEditorDoc);
var
  Link: TConnection;
  Doc: TTextDocument;
  Path: string;
begin
  Path := ADoc.Path;
  if FTreeDocs.TryGetValue(Path, Doc) then
  begin
    if Doc = ADoc.Editor.Document then
      Exit;
    { The file was closed and opened again: a new document, so the tree
      and the listener on the old one go. }
    if FTreeLinks.TryGetValue(Path, Link) then
      Doc.Changed.Disconnect(Link);
    FTrees.Remove(Path);
    FTreeVersions.Remove(Path);
  end;
  FTreeDocs[Path] := ADoc.Editor.Document;
  FTreeLinks[Path] := ADoc.Editor.Document.Changed.Connect(
    procedure [Weak Self] (C: TTextChange)
    begin
      if Self <> nil then
        Self.TextEdited(Path, C);
    end);
end;

{ An edit since the cached tree joins the pending one; a replaced text,
  or an edit after one the tree has not seen, drops the tree. }
procedure THexagramWindow.TextEdited(const APath: string; const AChange: TTextChange);
var
  Seen: Int64;
  E: TPendingEdit;
  D: TEditorDoc;
  T: TGreen;
  Start, NewEnd, Len, Before: Int;
begin
  if not AChange.Reset then
  begin
    FRecent.Edited(APath, AChange.Start.Line, AChange.OldEnd.Line, AChange.NewEnd.Line);
    FRecent.Change(Location(APath, AChange.NewEnd.Line, AChange.NewEnd.Col));
  end;
  if not FTrees.TryGetValue(APath, T) then
    Exit;
  D := FEditors.DocOf(APath);
  if AChange.Reset or (D = nil) or not FTreeEdits.TryGetValue(APath, E) or
    not FTreeSeen.TryGetValue(APath, Seen) or (Seen <> AChange.Version - 1) then
  begin
    FTrees.Remove(APath);
    FTreeVersions.Remove(APath);
    Exit;
  end;
  { Offsets in the text after the edit.  What follows the edit is
    unchanged, so its old end is as far from the old text's end as its
    new end is from the new text's; the old text is the tree's with the
    pending edits applied. }
  Start := OffsetOfPos(D.Editor, AChange.Start);
  NewEnd := OffsetOfPos(D.Editor, AChange.NewEnd);
  Len := Length(D.Editor.Text);
  Before := T.Width;
  if E.Valid then
    Before := Before + E.NewLength - E.OldLength;
  MergeEdit(E, Start, Before - (Len - NewEnd) - Start, NewEnd - Start);
  FTreeSeen[APath] := AChange.Version;
  FTreeEdits[APath] := E;
end;

{ Highlight the partner of the block keyword or bracket at the caret. }
procedure THexagramWindow.UpdatePairMarks();
var
  D: TEditorDoc;
  A, B, LA, LB: Int;
  M: TCodeMarks;
  PA, PB: TCodePos;
begin
  D := FEditors.Active();
  if D = nil then
    Exit;
  SetLength(M, 0);
  if IsPascalPath(D.Path) and
    MatchingPair(TreeOf(D), OffsetOfPos(D.Editor, D.Editor.Caret), A, B, LA, LB) then
  begin
    PA := PosOfOffset(D.Editor.Text, A);
    PB := PosOfOffset(D.Editor.Text, B);
    SetLength(M, 2);
    M[0] := CodeMark(PA.Line, PA.Col, LA);
    M[1] := CodeMark(PB.Line, PB.Col, LB);
  end;
  D.Editor.SetPairMarks(M);
end;

{ The breadcrumbs and pair marks come from the file's tree.  When an edit
  moved the caret, they wait for the caret to rest (the usage marks'
  timer): re-parsing on every key made typing slow in a large file, most of
  all outside a routine, where only a full parse will do. }
procedure THexagramWindow.CaretMoved();
var
  D: TEditorDoc;
  Typed: Boolean;
begin
  D := FEditors.Active();
  Typed := (D <> nil) and IsPascalPath(D.Path) and (D.Path = FCaretPath) and
    (D.Editor.Document.Version <> FCaretVersion);
  if D <> nil then
  begin
    FCaretPath := D.Path;
    FCaretVersion := D.Editor.Document.Version;
  end;
  if Typed then
  begin
    FTreeDeferred := True;
    FStatus.SetField(1, IntToStr(D.Editor.Caret.Line + 1) + ':' + IntToStr(D.Editor.Caret.Col + 1));
    D.Editor.SetPairMarks(nil);
  end
  else
  begin
    FTreeDeferred := False;
    UpdateStatus();
    UpdatePairMarks();
  end;
  ScheduleUsageMarks();
end;

{ The marks of the uses at the caret go as soon as it leaves them, and are
  worked out again once it rests. }
procedure THexagramWindow.ScheduleUsageMarks();
var
  D: TEditorDoc;
  I: Int;
  C: TCodePos;
  Inside: Boolean;
begin
  D := FEditors.Active();
  if D = nil then
    Exit;
  C := D.Editor.Caret;
  Inside := False;
  for I := 0 to D.Editor.UsageMarkCount() - 1 do
    if (D.Editor.UsageMark(I).Line = C.Line) and (C.Col >= D.Editor.UsageMark(I).Col) and
      (C.Col <= D.Editor.UsageMark(I).Col + D.Editor.UsageMark(I).Length) then
      Inside := True;
  if not Inside then
    D.Editor.SetUsageMarks(nil);
  if not IsPascalPath(D.Path) then
    Exit;
  if FUsagePending then
    Backend().StopTimer(FUsageTimer);
  FUsagePending := True;
  FUsageTimer := Backend().StartTimer(250, procedure [Weak Self] ()
    begin
      if Self <> nil then
      begin
        Self.FUsagePending := False;
        if Self.FTreeDeferred then
        begin
          Self.FTreeDeferred := False;
          Self.UpdateStatus();
          Self.UpdatePairMarks();
        end;
        Self.UpdateUsageMarks();
      end;
    end);
end;

{ Highlight Usages in File: every name in the active file that resolves to
  the declaration of the one at the caret (that declaration and a
  routine's implementation included). }
procedure THexagramWindow.UpdateUsageMarks();
var
  D: TEditorDoc;
  Text: string;
  At, Impl: Int;
  T, U: TDeclTarget;
  Finder: TDeclFinder;
  Toks: TList<TLexToken>;
  Tok: TLexToken;
  Name: string;
  M: TCodeMarks;
  P: TCodePos;
  N: Int;
begin
  D := FEditors.Active();
  if (D = nil) or not IsPascalPath(D.Path) then
    Exit;
  Text := D.Editor.Text;
  At := OffsetOfPos(D.Editor, D.Editor.Caret);
  if ((At >= Length(Text)) or not IsWordByte(Text[At])) and ((At = 0) or not IsWordByte(Text[At - 1])) then
  begin
    D.Editor.SetUsageMarks(nil);
    Exit;
  end;
  Finder := TDeclFinder.Create(
    function (const AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Self.UnitSource(AUnit, APath, AText);
    end);
  T := Finder.Find(D.Path, Text, At);
  SetLength(M, 0);
  if T.Found then
  begin
    Impl := -1;
    if T.Path = D.Path then
      Impl := Counterpart(TreeOf(D), T.Offset);
    Toks := Lex(Text);
    N := 0;
    while (At > 0) and IsWordByte(Text[At - 1]) do
      At := At - 1;
    Name := '';
    while (At + Length(Name) < Length(Text)) and IsWordByte(Text[At + Length(Name)]) do
      Name := Name + Copy(Text, At + Length(Name), 1);
    for Tok in Toks do
    begin
      if (Tok.Kind <> skIdent) or not SameText(Copy(Text, Tok.Start, Tok.Len), Name) then
        Continue;
      if not (((T.Path = D.Path) and ((Tok.Start = T.Offset) or (Tok.Start = Impl)))) then
      begin
        U := Finder.Find(D.Path, Text, Tok.Start);
        if not U.Found or (U.Path <> T.Path) or ((U.Offset <> T.Offset) and (U.Offset <> Impl)) then
          Continue;
      end;
      P := PosOfOffset(Text, Tok.Start);
      SetLength(M, N + 1);
      M[N] := CodeMark(P.Line, P.Col, Tok.Len);
      N := N + 1;
    end;
  end;
  D.Editor.SetUsageMarks(M);
end;

procedure THexagramWindow.ScheduleSyntaxCheck(const APath: string);
begin
  if not IsPascalPath(APath) then
    Exit;
  if FSyntaxPending then
    Backend().StopTimer(FSyntaxTimer);
  FSyntaxPending := True;
  FSyntaxPath := APath;
  FSyntaxTimer := Backend().StartTimer(300, procedure [Weak Self] ()
    begin
      if Self <> nil then
      begin
        Self.FSyntaxPending := False;
        Self.CheckSyntax(Self.FSyntaxPath);
      end;
    end);
end;

{ Parse APath's editor text and underline its syntax errors. }
procedure THexagramWindow.CheckSyntax(const APath: string);
var
  D: TEditorDoc;
begin
  D := FEditors.DocOf(APath);
  if D = nil then
    Exit;
  FSyntaxErrors[APath] := SyntaxErrors(TreeOf(D));
  if (FIndex <> nil) and IsPascalSource(APath) then
    FIndex.Update(APath, D.Editor.Text, TreeOf(D));
  UpdateFolds(D);
  ApplyProblems(D);
  UpdateStatus();
  if FEditors.Active() = D then
    RefreshStructure();
end;

{ The editor's fold regions from the file's tree (hx.lang.queries). }
procedure THexagramWindow.UpdateFolds(ADoc: TEditorDoc);
var
  Ranges: TList<TFoldRange>;
  Regions: TFoldRegions;
  Starts: TList<Int>;
  Text: string;
  I: Int;

  { The line holding AOffset: the last line start at or before it. }
  function LineAt(AOffset: Int): Int;
  var
    Lo, Hi, Mid: Int;
  begin
    Lo := 0;
    Hi := Starts.Count - 1;
    while Lo < Hi do
    begin
      Mid := (Lo + Hi + 1) div 2;
      if Starts[Mid] <= AOffset then
        Lo := Mid
      else
        Hi := Mid - 1;
    end;
    Result := Lo;
  end;

begin
  if (ADoc = nil) or not IsPascalPath(ADoc.Path) then
    Exit;
  Ranges := FoldRanges(TreeOf(ADoc));
  Text := ADoc.Editor.Text;
  Starts := TList<Int>.Create();
  Starts.Add(0);
  for I := 0 to Length(Text) - 1 do
    if Text[I] = 10 then
      Starts.Add(I + 1);
  SetLength(Regions, Ranges.Count);
  for I := 0 to Ranges.Count - 1 do
    Regions[I] := FoldRegion(LineAt(Ranges[I].Start), LineAt(Ranges[I].EndOffset - 1));
  ADoc.Editor.SetFoldRegions(Regions);
end;

{ Collapse: the innermost region at the caret not yet folded.  Expand:
  the folded one starting on the caret's line, else the innermost folded
  one around it. }
procedure THexagramWindow.FoldAtCaret(AFold: Boolean);
var
  D: TEditorDoc;
  E: TCodeEditor;
  I, Best, Line: Int;
  R: TFoldRegion;
begin
  D := FEditors.Active();
  if D = nil then
    Exit;
  E := D.Editor;
  Line := E.Caret.Line;
  if not AFold and E.IsFolded(Line) then
  begin
    E.SetFolded(Line, False);
    Exit;
  end;
  Best := -1;
  for I := 0 to E.FoldRegionCount() - 1 do
  begin
    R := E.FoldRegionAt(I);
    if (R.StartLine <= Line) and (Line <= R.EndLine) and (E.IsFolded(R.StartLine) <> AFold) then
      if (Best < 0) or (R.EndLine - R.StartLine < E.FoldRegionAt(Best).EndLine - E.FoldRegionAt(Best).StartLine) then
        Best := I;
  end;
  if Best >= 0 then
    E.SetFolded(E.FoldRegionAt(Best).StartLine, AFold);
end;

procedure THexagramWindow.FoldEverything(AFold: Boolean);
begin
  if FEditors.Active() <> nil then
    FEditors.Active().Editor.FoldAll(AFold);
end;

function Before(const A, B: TCodePos): Boolean;
begin
  Result := (A.Line < B.Line) or ((A.Line = B.Line) and (A.Col < B.Col));
end;

{ Where AText ends when it starts at AStart. }
function EndOf(const AStart: TCodePos; const AText: string): TCodePos;
var
  I: Int;
begin
  Result := AStart;
  for I := 0 to Length(AText) - 1 do
    if AText[I] = 10 then
    begin
      Result.Line := Result.Line + 1;
      Result.Col := 0;
    end
    else
      Result.Col := Result.Col + 1;
end;

{ Code > Comment with Line Comment: the caret's line, or the selected
  lines, commented or uncommented as one edit (hx.core.comments). }
procedure THexagramWindow.CommentLines();
var
  D: TEditorDoc;
  E: TCodeEditor;
  A, B: TCodePos;
  First, Last, I: Int;
  Old, New: TList<string>;
  Text: string;
  Selected: Boolean;
begin
  D := FEditors.Active();
  if D = nil then
    Exit;
  E := D.Editor;
  A := E.Anchor;
  B := E.Caret;
  if Before(B, A) then
  begin
    A := E.Caret;
    B := E.Anchor;
  end;
  Selected := (A.Line <> B.Line) or (A.Col <> B.Col);
  First := A.Line;
  Last := B.Line;
  { A selection ending at the start of a line does not take that line. }
  if Selected and (B.Col = 0) and (Last > First) then
    Last := Last - 1;
  Old := TList<string>.Create();
  for I := First to Last do
    Old.Add(E.Line(I));
  New := ToggleLineComments(Old);
  Text := '';
  for I := 0 to New.Count - 1 do
  begin
    if I > 0 then
      Text := Text + #10;
    Text := Text + New[I];
  end;
  E.SetSelection(CodePos(First, 0), CodePos(Last, Length(E.Line(Last))));
  E.ReplaceSelection(Text);
  if Selected then
    E.SetSelection(CodePos(First, 0), CodePos(Last, Length(E.Line(Last))))
  else if Last + 1 < E.LineCount() then
    E.SetCaret(Last + 1, B.Col)
  else
    E.SetCaret(Last, Length(E.Line(Last)));
end;

{ Code > Comment with Block Comment: the selection wrapped in a comment
  or unwrapped, still selected; with none, an empty comment at the
  caret. }
procedure THexagramWindow.CommentBlock();
var
  D: TEditorDoc;
  E: TCodeEditor;
  A, B: TCodePos;
  Text: string;
begin
  D := FEditors.Active();
  if D = nil then
    Exit;
  E := D.Editor;
  A := E.Anchor;
  B := E.Caret;
  if Before(B, A) then
  begin
    A := E.Caret;
    B := E.Anchor;
  end;
  if (A.Line = B.Line) and (A.Col = B.Col) then
  begin
    E.ReplaceSelection('{}');
    E.SetCaret(A.Line, A.Col + 1);
    Exit;
  end;
  Text := ToggleBlockComment(E.SelectedText());
  E.ReplaceSelection(Text);
  E.SetSelection(A, EndOf(A, Text));
end;

procedure THexagramWindow.GrowSelection();
var
  D: TEditorDoc;
  S, E, NS, NE: Int;
begin
  D := FEditors.Active();
  if (D = nil) or not IsPascalPath(D.Path) then
    Exit;
  S := OffsetOfPos(D.Editor, D.Editor.Anchor);
  E := OffsetOfPos(D.Editor, D.Editor.Caret);
  if S > E then
  begin
    NS := S;
    S := E;
    E := NS;
  end;
  { A selection made some other way starts the steps afresh. }
  if (FSelPath <> D.Path) or (S <> FSelLastStart) or (E <> FSelLastEnd) then
    FSelSteps.Clear();
  if not ExtendSelection(TreeOf(D), S, E, NS, NE) then
    Exit;
  FSelSteps.Add(S);
  FSelSteps.Add(E);
  FSelPath := D.Path;
  FSelLastStart := NS;
  FSelLastEnd := NE;
  D.Editor.SetSelection(PosOfOffset(D.Editor.Text, NS), PosOfOffset(D.Editor.Text, NE));
end;

procedure THexagramWindow.NarrowSelection();
var
  D: TEditorDoc;
  S, E: Int;
begin
  D := FEditors.Active();
  if (D = nil) or (FSelSteps.Count < 2) or (FSelPath <> D.Path) then
    Exit;
  S := FSelSteps[FSelSteps.Count - 2];
  E := FSelSteps[FSelSteps.Count - 1];
  FSelSteps.Delete(FSelSteps.Count - 1);
  FSelSteps.Delete(FSelSteps.Count - 1);
  FSelLastStart := S;
  FSelLastEnd := E;
  D.Editor.SetSelection(PosOfOffset(D.Editor.Text, S), PosOfOffset(D.Editor.Text, E));
end;

function THexagramWindow.IndexPaths(): TList<string>;
var
  I: Int;
  D: string;
  E: TDirEntry;
begin
  Result := TList<string>.Create();
  for I := 0 to FFiles.Count - 1 do
    if IsPascalSource(FFiles[I].Path) then
      Result.Add(FFiles[I].Path);
  for D in FToolchainDirs do
    if FFs.IsDirectory(D) then
      for E in FFs.List(D) do
        if not E.IsDir and IsPascalSource(E.Name) then
          Result.Add(JoinPath(D, E.Name));
end;

procedure THexagramWindow.StartIndexing(ABackground: Boolean);
begin
  if not ABackground then
  begin
    IndexReady(BuildIndex(IndexPaths(), FFs, FProject.ProjectDir, FIndexCacheDir));
    Exit;
  end;
  if FIndexJob <> nil then
    Exit;
  FStatus.SetField(0, 'Indexing…');
  FIndexJob := TIndexJob.Create(IndexPaths(), FFs, FProject.ProjectDir, FIndexCacheDir, Backend(),
    procedure [Weak Self] (AIndex: TCodeIndex)
    begin
      if Self <> nil then
        Self.IndexReady(AIndex);
    end);
end;

function THexagramWindow.Indexing(): Boolean;
begin
  Result := FIndexJob <> nil;
end;

procedure THexagramWindow.StopBackgroundWork();
var
  J: TThread;
begin
  J := FIndexJob;
  FIndexJob := nil;
  if J <> nil then
  begin
    J.Terminate();
    J.WaitFor();
  end;
  if FDiskWatch <> nil then
    FDiskWatch.Stop();
end;

procedure THexagramWindow.IndexReady(AIndex: TCodeIndex);
begin
  if FIndexJob <> nil then
  begin
    FIndexJob.WaitFor();
    FIndexJob := nil;
    FStatus.SetField(0, 'Indexed ' + IntToStr(AIndex.FileCount()) + ' files');
  end;
  FIndex := AIndex;
  FRefresh := nil;
  StartRefresh();
end;

function SymbolIcon(const S: TCodeSymbol): string;
var
  It: TOutlineItem;
begin
  It.Kind := S.Kind;
  if S.Container <> '' then
    It.Depth := 1
  else
    It.Depth := 0;
  Result := OutlineIcon(It);
end;

{ Declarations from the index, as it ranks them: the name, then the type
  it belongs to, its signature and its unit. }
function THexagramWindow.SymbolItems(const APattern: string; ATypesOnly: Boolean): TChooserItems;
var
  S: TCodeSymbol;
  It: TChooserItem;
  Score: Int;
begin
  Result := TChooserItems.Create();
  if FIndex = nil then
    Exit;
  for S in FIndex.FindSymbols(APattern, ATypesOnly, 100) do
  begin
    It.Text := S.Name;
    It.Detail := S.Detail + '  ' + S.UnitName;
    if S.Container <> '' then
      It.Detail := S.Container + S.Detail + '  ' + S.UnitName;
    It.Key := 'symbol:' + IntToStr(S.Offset) + ':' + S.Path;
    It.Icon := Icon(SymbolIcon(S));
    if not FuzzyMatch(APattern, S.Name, Score, It.Positions) then
      SetLength(It.Positions, 0);
    Result.Add(It);
  end;
end;

{ Ctrl+H: the type at the caret (the name there, else the type around it)
  with its ancestors, root first, and its subtypes indented below it. }
procedure THexagramWindow.ShowTypeHierarchy();
var
  D: TEditorDoc;
  Text, Name, Cur: string;
  At, S, E, I: Int;
  Sym: TCodeSymbol;
  Supers, A: TList<string>;
  Items: TChooserItems;
  Outl: TList<TOutlineItem>;

  function ItemFor(const AName, AIndent: string): TChooserItem;
  var
    T: TCodeSymbol;
  begin
    Result.Text := AIndent + AName;
    Result.Detail := '';
    Result.Key := '';
    Result.Icon := Icon('class');
    SetLength(Result.Positions, 0);
    if Self.FIndex.TypeSymbol(AName, T) then
    begin
      Result.Detail := T.UnitName;
      Result.Key := 'symbol:' + IntToStr(T.Offset) + ':' + T.Path;
      Result.Icon := Icon(SymbolIcon(T));
    end;
  end;

  procedure AddSubtypes(const AName, AIndent: string; ADepth: Int);
  var
    T: TCodeSymbol;
  begin
    if ADepth > 12 then
      Exit;
    for T in Self.FIndex.Subtypes(AName) do
    begin
      Items.Add(ItemFor(T.Name, AIndent + '  '));
      AddSubtypes(T.Name, AIndent + '  ', ADepth + 1);
    end;
  end;

begin
  D := FEditors.Active();
  if (D = nil) or not IsPascalPath(D.Path) then
    Exit;
  if FIndex = nil then
  begin
    FStatus.SetField(0, 'Indexing: the hierarchy is available when it is done');
    Exit;
  end;
  Text := D.Editor.Text;
  At := OffsetOfPos(D.Editor, D.Editor.Caret);
  S := At;
  while (S > 0) and IsWordByte(Text[S - 1]) do
    S := S - 1;
  E := At;
  while (E < Length(Text)) and IsWordByte(Text[E]) do
    E := E + 1;
  Name := Copy(Text, S, E - S);
  if not FIndex.TypeSymbol(Name, Sym) then
  begin
    { The type declared around the caret. }
    Name := '';
    Outl := Outline(TreeOf(D));
    for I := 0 to Outl.Count - 1 do
      if IsTypeKind(Outl[I].Kind) and (Outl[I].DeclStart <= At) and (At < Outl[I].DeclEnd) then
        Name := Outl[I].Name;
    if (Name = '') or not FIndex.TypeSymbol(Name, Sym) then
    begin
      FStatus.SetField(0, 'No type at the caret');
      Exit;
    end;
  end;
  Name := Sym.Name;
  Supers := TList<string>.Create();
  Cur := Name;
  while True do
  begin
    A := FIndex.Ancestors(Cur);
    if (A.Count = 0) or (Supers.IndexOf(A[0]) >= 0) or SameText(A[0], Name) then
      Break;
    Supers.Insert(0, A[0]);
    Cur := A[0];
  end;
  Items := TChooserItems.Create();
  for Cur in Supers do
    Items.Add(ItemFor(Cur, ''));
  Items.Add(ItemFor(Name, ''));
  AddSubtypes(Name, '', 0);
  ShowChooser('Hierarchy of ' + Name, 'Type to filter',
    function (const APattern: string): TChooserItems
    var
      It: TChooserItem;
    begin
      Result := TChooserItems.Create();
      for It in Items do
        if (APattern = '') or (Pos(LowerCase(APattern), LowerCase(It.Text)) >= 0) then
          Result.Add(It);
    end);
end;

{ The callers of the routine whose name is at AOffset of APath (its
  declaration, or its body's heading): through Find Usages, of the
  declaration and its body. }
function THexagramWindow.CallersAt(const APath: string; AOffset: Int): TList<TCaller>;
var
  T, Impl: TDeclTarget;
  Also: TList<TDeclTarget>;
  Text, DeclText, Name: string;
  E: Int;
begin
  Result := TList<TCaller>.Create();
  if (FIndex = nil) or not SourceText(APath, Text) then
    Exit;
  T := FindDeclaration(APath, Text, AOffset,
    function (const AUnit: string; out P, AT: string): Boolean
    begin
      Result := Self.UnitSource(AUnit, P, AT);
    end);
  if not T.Found then
  begin
    T.Found := True;
    T.Path := APath;
    T.Offset := AOffset;
  end;
  if not SourceText(T.Path, DeclText) then
    Exit;
  E := T.Offset;
  while (E < Length(DeclText)) and IsWordByte(DeclText[E]) do
    E := E + 1;
  Name := Copy(DeclText, T.Offset, E - T.Offset);
  Also := TList<TDeclTarget>.Create();
  Impl := T;
  Impl.Offset := Counterpart(Parse(DeclText), T.Offset);
  if (Impl.Offset >= 0) and (Impl.Offset <> T.Offset) then
    Also.Add(Impl);
  Result := CallersOf(FIndex, T, Also, Name,
    function (const P: string; out AText: string): Boolean
    begin
      Result := Self.SourceText(P, AText);
    end);
end;

{ Ctrl+Alt+H: the callers of the routine named at the caret, or of the
  one the caret is in, in the Hierarchy tool window. }
procedure THexagramWindow.ShowCallHierarchy();
var
  D: TEditorDoc;
  T: TDeclTarget;
  Text, Name: string;
  At, E, I, Best, Span: Int;
  Items: TList<TOutlineItem>;
begin
  D := FEditors.Active();
  if (D = nil) or not IsPascalPath(D.Path) then
    Exit;
  if FIndex = nil then
  begin
    FStatus.SetField(0, 'Indexing: the hierarchy is available when it is done');
    Exit;
  end;
  Text := D.Editor.Text;
  At := OffsetOfPos(D.Editor, D.Editor.Caret);
  T := FindDeclaration(D.Path, Text, At,
    function (const AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Self.UnitSource(AUnit, APath, AText);
    end);
  if not T.Found then
  begin
    { The routine around the caret: its own name, after its type's. }
    Items := Outline(TreeOf(D));
    Best := -1;
    Span := MaxInt;
    for I := 0 to Items.Count - 1 do
      if (Items[I].Kind in [okConstructor, okDestructor, okProcedure, okFunction, okOperator]) and
        (Items[I].DeclStart <= At) and (At < Items[I].DeclEnd) and (Items[I].DeclEnd - Items[I].DeclStart < Span) then
      begin
        Best := I;
        Span := Items[I].DeclEnd - Items[I].DeclStart;
      end;
    if Best < 0 then
    begin
      FStatus.SetField(0, 'No routine at the caret');
      Exit;
    end;
    T.Found := True;
    T.Path := D.Path;
    T.Offset := Items[Best].Offset;
    while (T.Offset < Length(Text)) and (IsWordByte(Text[T.Offset]) or (Text[T.Offset] = Ord('.'))) do
      T.Offset := T.Offset + 1;
    while (T.Offset > Items[Best].Offset) and IsWordByte(Text[T.Offset - 1]) do
      T.Offset := T.Offset - 1;
  end;
  if not SourceText(T.Path, Text) then
    Exit;
  E := T.Offset;
  while (E < Length(Text)) and IsWordByte(Text[E]) do
    E := E + 1;
  Name := Copy(Text, T.Offset, E - T.Offset);
  FHierarchy.ShowCallers(Name, T.Path, T.Offset);
  ShowBottom(5);
end;

{ Ctrl+U: the declaration of the method the one at the caret overrides. }
procedure THexagramWindow.GoToSuperMethod();
var
  D: TEditorDoc;
  T: TDeclTarget;
begin
  D := FEditors.Active();
  if (D = nil) or not IsPascalPath(D.Path) then
    Exit;
  T := SuperMethod(D.Path, D.Editor.Text, OffsetOfPos(D.Editor, D.Editor.Caret),
    function (const AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Self.UnitSource(AUnit, APath, AText);
    end);
  if not T.Found then
  begin
    FStatus.SetField(0, 'No super method');
    Exit;
  end;
  if T.Path <> D.Path then
    Jump(T.Path, -1, 0);
  JumpToOffset(T.Offset);
end;

{ The usages of the declaration the name at the caret refers to, and that
  name as the declaration spells it; nil (with a word in the status bar)
  when there is no such declaration or the index is not ready. }
function THexagramWindow.UsagesAtCaret(out AName: string): TList<TSearchHit>;
var
  D: TEditorDoc;
  T, Impl: TDeclTarget;
  Also: TList<TDeclTarget>;
  Text, DeclText: string;
  At, S, E: Int;
begin
  Result := nil;
  AName := '';
  D := FEditors.Active();
  if (D = nil) or not IsPascalPath(D.Path) then
    Exit;
  if FIndex = nil then
  begin
    FStatus.SetField(0, 'Indexing: usages are available when it is done');
    Exit;
  end;
  Text := D.Editor.Text;
  At := OffsetOfPos(D.Editor, D.Editor.Caret);
  S := At;
  while (S > 0) and IsWordByte(Text[S - 1]) do
    S := S - 1;
  E := At;
  while (E < Length(Text)) and IsWordByte(Text[E]) do
    E := E + 1;
  AName := Copy(Text, S, E - S);
  T := FindDeclaration(D.Path, Text, At,
    function (const AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Self.UnitSource(AUnit, APath, AText);
    end);
  if (AName = '') or not T.Found then
  begin
    FStatus.SetField(0, 'Cannot find the declaration');
    Exit;
  end;
  { The declaration's own spelling. }
  DeclText := Text;
  if (T.Path = D.Path) or UnitSource(ChangeFileExt(BaseName(T.Path), ''), T.Path, DeclText) then
  begin
    E := T.Offset;
    while (E < Length(DeclText)) and IsWordByte(DeclText[E]) do
      E := E + 1;
    AName := Copy(DeclText, T.Offset, E - T.Offset);
  end;
  { A routine's implementation is a usage too. }
  Also := TList<TDeclTarget>.Create();
  Impl := T;
  Impl.Offset := Counterpart(Parse(DeclText), T.Offset);
  if Impl.Offset >= 0 then
    Also.Add(Impl);
  Result := FindUsages(FIndex, T, Also, AName,
    function (const APath: string; out AText: string): Boolean
    begin
      Result := True;
      if Self.FEditors.DocOf(APath) <> nil then
        AText := Self.FEditors.DocOf(APath).Editor.Text
      else
        try
          AText := Self.FFs.ReadText(APath);
        except
          on E: EFileError do
            Result := False;
        end;
    end);
end;

{ Alt+F7: the usages in the Find tool window. }
procedure THexagramWindow.FindUsagesAtCaret();
var
  Name: string;
  Hits: TList<TSearchHit>;
  Seen: TDictionary<string, Boolean>;
  H: TSearchHit;
  Files: Int;
begin
  Hits := UsagesAtCaret(Name);
  if Hits = nil then
    Exit;
  Seen := TDictionary<string, Boolean>.Create();
  for H in Hits do
    Seen[H.Path] := True;
  Files := Seen.Count;
  ShowBottom(0);
  if Files = 1 then
    FFind.ShowHits(Hits, 'Usages of ' + Name + ': ' + IntToStr(Hits.Count) + ' in 1 file')
  else
    FFind.ShowHits(Hits, 'Usages of ' + Name + ': ' + IntToStr(Hits.Count) + ' in ' + IntToStr(Files) + ' files');
end;

{ Ctrl+Alt+F7: the usages in a popup, filtered as typed. }
procedure THexagramWindow.ShowUsagesAtCaret();
var
  Name: string;
  Hits: TList<TSearchHit>;
begin
  Hits := UsagesAtCaret(Name);
  if Hits = nil then
    Exit;
  ShowChooser('Usages of ' + Name, 'Type to filter',
    function (const APattern: string): TChooserItems
    var
      H: TSearchHit;
      It: TChooserItem;
    begin
      Result := TChooserItems.Create();
      for H in Hits do
      begin
        It.Text := Trim(H.LineText);
        It.Detail := BaseName(H.Path) + ':' + IntToStr(H.Line + 1);
        It.Key := 'line:' + IntToStr(H.Line) + ':' + IntToStr(H.Col) + ':' + H.Path;
        It.Icon := Icon('find');
        SetLength(It.Positions, 0);
        if (APattern = '') or (Pos(LowerCase(APattern), LowerCase(It.Text + ' ' + It.Detail)) >= 0) then
          Result.Add(It);
      end;
    end);
end;

function THexagramWindow.InToolchain(const APath: string): Boolean;
var
  I: Int;
begin
  for I := 0 to FToolchainDirs.Count - 1 do
    if StartsStr(IncludeTrailingPathDelimiter(FToolchainDirs[I]), APath) then
      Exit(True);
  Result := False;
end;

function THexagramWindow.UnitSource(const AUnitName: string; out APath, AText: string): Boolean;
var
  I, J: Int;
  B, N: string;
  Names: array of string;
begin
  Result := False;
  N := LowerCase(AUnitName);
  for I := 0 to FFiles.Count - 1 do
  begin
    B := LowerCase(BaseName(FFiles[I].Path));
    if (B = N + '.pas') or (B = N + '.pp') then
    begin
      APath := FFiles[I].Path;
      if FEditors.DocOf(APath) <> nil then
        AText := FEditors.DocOf(APath).Editor.Text
      else
        try
          AText := FFs.ReadText(APath);
        except
          on E: EFileError do
            Continue;
        end;
      Exit(True);
    end;
  end;
  { Then the compiler's own units, as its loader looks for them. }
  Names := [N + '.pas', N + '.pp', AUnitName + '.pas', AUnitName + '.pp'];
  for I := 0 to FToolchainDirs.Count - 1 do
    for J := 0 to High(Names) do
    begin
      APath := JoinPath(FToolchainDirs[I], Names[J]);
      if not FFs.Exists(APath) then
        Continue;
      if FEditors.DocOf(APath) <> nil then
        AText := FEditors.DocOf(APath).Editor.Text
      else
        try
          AText := FFs.ReadText(APath);
        except
          on E: EFileError do
            Continue;
        end;
      Exit(True);
    end;
end;

{ The declaration of the name at the caret, in this file or a used unit. }
{ For a name the resolver cannot see from here (most often: its unit is
  not in the uses clause), the unit-level declarations of that name the
  index knows.  One is opened, saying why the name is not visible; more
  are offered.  False when the name is a member (after a dot) or the
  index has none. }
function THexagramWindow.GoToIndexedDeclaration(ADoc: TEditorDoc): Boolean;
var
  Text, Name, UnitName: string;
  At, S, E: Int;
  Found, Cands: TCodeSymbols;
  Sym: TCodeSymbol;
  Items: TChooserItems;
  It: TChooserItem;
  Used: TList<string>;
  InUses: Boolean;
begin
  Result := False;
  if FIndex = nil then
    Exit;
  Text := ADoc.Editor.Text;
  At := OffsetOfPos(ADoc.Editor, ADoc.Editor.Caret);
  S := At;
  while (S > 0) and IsWordByte(Text[S - 1]) do
    S := S - 1;
  E := At;
  while (E < Length(Text)) and IsWordByte(Text[E]) do
    E := E + 1;
  if (E = S) or ((S > 0) and (Text[S - 1] = Ord('.'))) or ((Text[S] >= Ord('0')) and (Text[S] <= Ord('9'))) then
    Exit;
  Name := Copy(Text, S, E - S);
  Found := FIndex.TopLevelNamed(Name);
  Cands := TCodeSymbols.Create();
  for Sym in Found do
    if Sym.Path <> ADoc.Path then
      Cands.Add(Sym);
  if Cands.Count = 0 then
    Exit;
  Result := True;
  if Cands.Count = 1 then
  begin
    Sym := Cands[0];
    UnitName := Sym.UnitName;
    InUses := False;
    Used := UsedUnitNames(TreeOf(ADoc), At);
    for Text in Used do
      if SameText(Text, UnitName) then
        InUses := True;
    Jump(Sym.Path, -1, 0);
    JumpToOffset(Sym.Offset);
    if InUses then
      FStatus.SetField(0, Sym.Name + ' is declared in ' + UnitName)
    else
      FStatus.SetField(0, Sym.Name + ' is declared in ' + UnitName + ', which is not in the uses clause');
    Exit;
  end;
  Items := TChooserItems.Create();
  for Sym in Cands do
  begin
    It.Text := Sym.Name;
    It.Detail := Sym.Detail + '  ' + Sym.UnitName;
    It.Key := 'symbol:' + IntToStr(Sym.Offset) + ':' + Sym.Path;
    It.Icon := Icon(SymbolIcon(Sym));
    SetLength(It.Positions, 0);
    Items.Add(It);
  end;
  FStatus.SetField(0, Name + ' is not visible here; it is declared in ' + IntToStr(Cands.Count) + ' units');
  ShowChooser('Declarations of ' + Name, 'Type to filter',
    function (const APattern: string): TChooserItems
    var
      C: TChooserItem;
    begin
      Result := TChooserItems.Create();
      for C in Items do
        if (APattern = '') or (Pos(LowerCase(APattern), LowerCase(C.Detail)) >= 0) then
          Result.Add(C);
    end);
end;

procedure THexagramWindow.GoToDeclaration();
var
  D: TEditorDoc;
  T: TDeclTarget;
  Text: string;
  P: TCodePos;
begin
  D := FEditors.Active();
  if (D = nil) or not IsPascalPath(D.Path) then
    Exit;
  T := FindDeclaration(D.Path, D.Editor.Text, OffsetOfPos(D.Editor, D.Editor.Caret),
    function (const AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Self.UnitSource(AUnit, APath, AText);
    end);
  if not T.Found then
  begin
    if not GoToIndexedDeclaration(D) then
      FStatus.SetField(0, 'Cannot find the declaration');
    Exit;
  end;
  if T.Path = D.Path then
    Text := D.Editor.Text
  else if not UnitSource(ChangeFileExt(BaseName(T.Path), ''), T.Path, Text) then
    Exit;
  P := PosOfOffset(Text, T.Offset);
  Jump(T.Path, P.Line, P.Col);
end;

function THexagramWindow.SourceText(const APath: string; out AText: string): Boolean;
begin
  Result := True;
  if FEditors.DocOf(APath) <> nil then
    AText := FEditors.DocOf(APath).Editor.Text
  else
    try
      AText := FFs.ReadText(APath);
    except
      on E: EFileError do
        Result := False;
    end;
end;

{ Ctrl+Shift+E: the places visited and edited, the latest first: each
  one's line of code, then its file, line and the declaration around it. }
procedure THexagramWindow.ShowRecentLocations();
var
  Items: TChooserItems;
  It: TChooserItem;
  R: TRecentLocation;
  Cur: TLocation;
  HasCur: Boolean;
  I, J, At: Int;
  Text, Where: string;
  Lines: TList<string>;
  Outl: TList<TOutlineItem>;
  Texts: TDictionary<string, string>;
  Outlines: TDictionary<string, TList<TOutlineItem>>;
begin
  HasCur := CurrentLocation(Cur);
  Items := TChooserItems.Create();
  Texts := TDictionary<string, string>.Create();
  Outlines := TDictionary<string, TList<TOutlineItem>>.Create();
  for I := 0 to FRecent.Count() - 1 do
  begin
    R := FRecent.Item(I);
    if HasCur and (R.Path = Cur.Path) and (R.Line = Cur.Line) then
      Continue;
    if not Texts.TryGetValue(R.Path, Text) then
    begin
      if not SourceText(R.Path, Text) then
        Continue;
      Texts[R.Path] := Text;
      if IsPascalPath(R.Path) then
        Outlines[R.Path] := Outline(Parse(Text));
    end;
    Lines := SplitLines(Text);
    if R.Line >= Lines.Count then
      Continue;
    It.Text := Trim(Lines[R.Line]);
    Where := BaseName(R.Path) + ':' + IntToStr(R.Line + 1);
    if Outlines.TryGetValue(R.Path, Outl) then
    begin
      At := 0;
      for J := 0 to R.Line - 1 do
        At := At + Length(Lines[J]) + 1;
      for J := 0 to Outl.Count - 1 do
        if (Outl[J].DeclStart <= At) and (At < Outl[J].DeclEnd) then
          Text := Outl[J].Name;
      if Text <> Texts[R.Path] then
        Where := Where + '  ' + Text;
    end;
    if R.Changed then
      Where := Where + '  changed';
    It.Detail := Where;
    It.Key := 'line:' + IntToStr(R.Line) + ':' + IntToStr(R.Col) + ':' + R.Path;
    It.Icon := FileIcon(R.Path);
    SetLength(It.Positions, 0);
    Items.Add(It);
  end;
  ShowChooser('Recent Locations', 'Type to filter',
    function (const APattern: string): TChooserItems
    var
      C: TChooserItem;
    begin
      Result := TChooserItems.Create();
      for C in Items do
        if (APattern = '') or (Pos(LowerCase(APattern), LowerCase(C.Text + ' ' + C.Detail)) >= 0) then
          Result.Add(C);
    end);
end;

{ Go to Implementation: from a type to its descendants, from a method to
  the bodies of its overrides (one is opened, several offered); with none,
  the body of the declaration itself (declaration ↔ implementation). }
procedure THexagramWindow.GoToImplementation();
var
  D: TEditorDoc;
  T: TDeclTarget;
  L: TCodeSymbols;
  Sym: TCodeSymbol;
  Items: TChooserItems;
  It: TChooserItem;
  Text, Title: string;
  At: Int;

  { Where a symbol is implemented: a method's body, else its name. }
  function BodyOf(const S: TCodeSymbol): Int;
  var
    Src: string;
  begin
    Result := S.Offset;
    if (S.Container <> '') and not IsTypeKind(S.Kind) and Self.SourceText(S.Path, Src) then
    begin
      Result := Counterpart(Parse(Src), S.Offset);
      if Result < 0 then
        Result := S.Offset;
    end;
  end;

begin
  D := FEditors.Active();
  if (D = nil) or not IsPascalPath(D.Path) then
    Exit;
  T := FindDeclaration(D.Path, D.Editor.Text, OffsetOfPos(D.Editor, D.Editor.Caret),
    function (const AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Self.UnitSource(AUnit, APath, AText);
    end);
  if not T.Found then
  begin
    GoToCounterpart();
    Exit;
  end;
  L := nil;
  if FIndex <> nil then
    L := Implementations(FIndex, T.Path, T.Offset);
  if (L = nil) or (L.Count = 0) then
  begin
    { None below it: the declaration's own body, else the declaration. }
    if not SourceText(T.Path, Text) then
      Exit;
    At := Counterpart(Parse(Text), T.Offset);
    if At < 0 then
      At := T.Offset;
    if T.Path <> D.Path then
      Jump(T.Path, -1, 0);
    JumpToOffset(At);
    Exit;
  end;
  if L.Count = 1 then
  begin
    Jump(L[0].Path, -1, 0);
    JumpToOffset(BodyOf(L[0]));
    Exit;
  end;
  Items := TChooserItems.Create();
  for Sym in L do
  begin
    if Sym.Container = '' then
      It.Text := Sym.Name
    else
      It.Text := Sym.Container + '.' + Sym.Name;
    It.Detail := Sym.UnitName;
    It.Key := 'symbol:' + IntToStr(BodyOf(Sym)) + ':' + Sym.Path;
    It.Icon := Icon(SymbolIcon(Sym));
    SetLength(It.Positions, 0);
    Items.Add(It);
  end;
  Title := 'Implementations';
  ShowChooser(Title, 'Type to filter',
    function (const APattern: string): TChooserItems
    var
      C: TChooserItem;
    begin
      Result := TChooserItems.Create();
      for C in Items do
        if (APattern = '') or (Pos(LowerCase(APattern), LowerCase(C.Text)) >= 0) then
          Result.Add(C);
    end);
end;

{ From a routine's declaration to its implementation, and back. }
procedure THexagramWindow.GoToCounterpart();
var
  D: TEditorDoc;
  At: Int;
  P: TCodePos;
begin
  D := FEditors.Active();
  if (D = nil) or not IsPascalPath(D.Path) then
    Exit;
  At := Counterpart(TreeOf(D), OffsetOfPos(D.Editor, D.Editor.Caret));
  if At < 0 then
    Exit;
  P := PosOfOffset(D.Editor.Text, At);
  Jump(D.Path, P.Line, P.Col);
end;

procedure THexagramWindow.ApplyProblems(ADoc: TEditorDoc);
var
  P: TCodeProblems;
  I, N, Len: Int;
  Line: string;
  Errs: TList<TSyntaxError>;
  At: TCodePos;
begin
  N := 0;
  SetLength(P, 0);
  for I := 0 to FProblems.Count - 1 do
    if FProblems[I].Path = ADoc.Path then
    begin
      SetLength(P, N + 1);
      { The compiler gives a position; underline the word there. }
      Len := 1;
      if FProblems[I].Line < ADoc.Editor.LineCount() then
      begin
        Line := ADoc.Editor.Line(FProblems[I].Line);
        while (FProblems[I].Col + Len < Length(Line)) and IsWordByte(Line[FProblems[I].Col + Len]) do
          Len := Len + 1;
      end;
      if FProblems[I].Severity = dsError then
        P[N] := CodeProblem(FProblems[I].Line, FProblems[I].Col, Len, TColor.FromHex('#db3b4b'),
          FProblems[I].Message)
      else
        P[N] := CodeProblem(FProblems[I].Line, FProblems[I].Col, Len, TColor.FromHex('#e66d17'),
          FProblems[I].Message);
      N := N + 1;
    end;
  if FSyntaxErrors.TryGetValue(ADoc.Path, Errs) then
    for I := 0 to Errs.Count - 1 do
    begin
      SetLength(P, N + 1);
      At := PosOfOffset(ADoc.Editor.Text, Errs[I].Offset);
      Len := Errs[I].Length;
      if Len < 1 then
        Len := 1;
      P[N] := CodeProblem(At.Line, At.Col, Len, TColor.FromHex('#db3b4b'), Errs[I].Message);
      N := N + 1;
    end;
  ADoc.Editor.SetProblems(P);
end;

procedure THexagramWindow.UpdateToolButtons();
begin
  FProjectButton.Checked := (FSide.Collapsed = scNone) and FProjectPage.Visible;
  FStructureButton.Checked := (FSide.Collapsed = scNone) and FStructurePage.Visible;
  FFindButton.Checked := (FWork.Collapsed = scNone) and (FBottom.Current = 0);
  FBuildButton.Checked := (FWork.Collapsed = scNone) and (FBottom.Current = 1);
  FRunButton.Checked := (FWork.Collapsed = scNone) and (FBottom.Current = 2);
  FDebugButton.Checked := (FWork.Collapsed = scNone) and (FBottom.Current = 3);
  FTestsButton.Checked := (FWork.Collapsed = scNone) and (FBottom.Current = 4);
end;

procedure THexagramWindow.ShowSidePage(APage: Int);
begin
  FProjectPage.Visible := APage = 0;
  FStructurePage.Visible := APage = 1;
  FSide.Collapsed := scNone;
  if APage = 1 then
    RefreshStructure();
  UpdateToolButtons();
end;

procedure THexagramWindow.ToggleProject();
begin
  if (FSide.Collapsed = scNone) and FProjectPage.Visible then
    FSide.Collapsed := scFirst
  else
  begin
    ShowSidePage(0);
    FocusWidget(FTree, True);
  end;
  UpdateToolButtons();
end;

procedure THexagramWindow.ToggleStructure();
begin
  if (FSide.Collapsed = scNone) and FStructurePage.Visible then
    FSide.Collapsed := scFirst
  else
    ShowSidePage(1);
  UpdateToolButtons();
end;

function THexagramWindow.StructureVisible(): Boolean;
begin
  Result := (FSide.Collapsed = scNone) and FStructurePage.Visible;
end;

type
  { What a Structure row goes to. }
  TStructureEntry = class
  public
    Offset: Int;
  end;

{ The visible rows, a member indented under its type. }
function StructureRows(AItem: TTreeItem): string;
var
  C: Int;
begin
  Result := '';
  for C := 1 to AItem.Depth() do
    Result := Result + '  ';
  Result := Result + AItem.Text + AItem.Detail + #10;
  if AItem.Expanded then
    for C := 0 to AItem.ChildCount() - 1 do
      Result := Result + StructureRows(AItem.Child(C));
end;

function THexagramWindow.StructureText(): string;
var
  I: Int;
begin
  Result := '';
  for I := 0 to FStructure.RootCount() - 1 do
    Result := Result + StructureRows(FStructure.Root(I));
end;

{ An outline entry's icon, as File Structure shows it. }
function OutlineIcon(const AItem: TOutlineItem): string;
begin
  case AItem.Kind of
    okClass: Result := 'class';
    okRecord: Result := 'record';
    okInterface: Result := 'interface';
    okType: Result := 'type';
    okProperty: Result := 'property';
    okField: Result := 'field';
    okConst: Result := 'constant';
    okVar: Result := 'variable';
  else
    if AItem.Depth > 0 then
      Result := 'method'
    else
      Result := 'function';
  end;
end;

{ The active file's declarations, members under their types.  A type the
  user collapsed stays collapsed. }
procedure THexagramWindow.RefreshStructure();
var
  D: TEditorDoc;
  Items: TList<TOutlineItem>;
  Collapsed: TList<string>;
  Path: TList<TTreeItem>;
  I: Int;
  It: TTreeItem;
  E: TStructureEntry;
begin
  if not StructureVisible() then
    Exit;
  Collapsed := TList<string>.Create();
  for I := 0 to FStructure.RootCount() - 1 do
    if (FStructure.Root(I).ChildCount() > 0) and not FStructure.Root(I).Expanded then
      Collapsed.Add(FStructure.Root(I).Text);
  FStructure.ClearRoots();
  D := FEditors.Active();
  if (D <> nil) and IsPascalPath(D.Path) then
  begin
    Items := Outline(TreeOf(D));
    Path := TList<TTreeItem>.Create();
    for I := 0 to Items.Count - 1 do
    begin
      while Path.Count > Items[I].Depth do
        Path.Delete(Path.Count - 1);
      if Path.Count = 0 then
        It := FStructure.AddRoot(Items[I].Name)
      else
        It := Path[Path.Count - 1].Add(Items[I].Name);
      It.Detail := Items[I].Detail;
      It.Icon := Icon(OutlineIcon(Items[I]));
      It.Expanded := Collapsed.IndexOf(Items[I].Name) < 0;
      E := TStructureEntry.Create();
      E.Offset := Items[I].Offset;
      It.Data := E;
      Path.Add(It);
    end;
  end;
  FStructure.ItemsChanged();
end;

procedure THexagramWindow.ShowBottom(APage: Int);
begin
  FWork.Collapsed := scNone;
  FBottom.Current := APage;
  UpdateToolButtons();
end;

procedure THexagramWindow.ToggleBottom(APage: Int);
begin
  if (FWork.Collapsed = scNone) and (FBottom.Current = APage) then
  begin
    FWork.Collapsed := scSecond;
    UpdateToolButtons();
  end
  else
    ShowBottom(APage);
end;

procedure THexagramWindow.ToggleFind();
begin
  ToggleBottom(0);
end;

function THexagramWindow.BuildRunning(): Boolean;
begin
  Result := FBuildJob <> nil;
end;

function THexagramWindow.RunConfigs(): TRunConfigs;
var
  Problems: string;
begin
  Result := LoadRunConfigs(FFs, FProject, Problems);
  if Problems <> '' then
    FStatus.SetField(0, Problems);
end;

procedure THexagramWindow.RunConfig(AConfig: TRunConfig);
begin
  if AConfig = nil then
    Exit;
  FEditors.SaveAll();
  FLastRun := AConfig.Name;
  UpdateToolBar();
  ShowBottom(2);
  AConfig.Profiles := BuildProfiles(AConfig, FProject, False);
  FRun.Run(AConfig);
end;

{ Shift+F10: the configuration selected on the toolbar. }
procedure THexagramWindow.RunLast();
var
  Name: string;
begin
  Name := SelectedRunConfig();
  if Name <> '' then
    RunConfig(FindRunConfig(RunConfigs(), Name))
  else
    ChooseRunConfig();
end;

procedure THexagramWindow.ChooseRunConfig();
begin
  if RunConfigs().Count = 0 then
  begin
    FStatus.SetField(0, 'No application module to run');
    Exit;
  end;
  ShowChooser('Run', 'Run configuration',
    function [Weak Self] (const APattern: string): TChooserItems
    var
      C: TRunConfigs;
      It: TChooserItem;
      I, S: Int;
    begin
      Result := TChooserItems.Create();
      if Self = nil then
        Exit;
      C := Self.RunConfigs();
      for I := 0 to C.Count - 1 do
        if MatchItem(APattern, C[I].Name, JoinArgs(C[I].Args), 'run:' + C[I].Name, Icon('run'), It, S) then
          Result.Add(It);
    end);
end;

procedure THexagramWindow.DebugConfig(AConfig: TRunConfig);
begin
  if AConfig = nil then
    Exit;
  FEditors.SaveAll();
  FLastRun := AConfig.Name;
  UpdateToolBar();
  ClearExecutionPoint();
  ShowBottom(3);
  AConfig.Profiles := BuildProfiles(AConfig, FProject, True);
  FDebug.Debug(AConfig);
end;

{ Shift+F9: as Shift+F10, under the debugger. }
procedure THexagramWindow.DebugLast();
var
  Name: string;
begin
  Name := SelectedRunConfig();
  if Name <> '' then
    DebugConfig(FindRunConfig(RunConfigs(), Name))
  else
    ChooseDebugConfig();
end;

procedure THexagramWindow.ChooseDebugConfig();
begin
  if RunConfigs().Count = 0 then
  begin
    FStatus.SetField(0, 'No application module to debug');
    Exit;
  end;
  ShowChooser('Debug', 'Run configuration',
    function [Weak Self] (const APattern: string): TChooserItems
    var
      C: TRunConfigs;
      It: TChooserItem;
      I, S: Int;
    begin
      Result := TChooserItems.Create();
      if Self = nil then
        Exit;
      C := Self.RunConfigs();
      for I := 0 to C.Count - 1 do
        if MatchItem(APattern, C[I].Name, JoinArgs(C[I].Args), 'debug:' + C[I].Name, Icon('debug'), It, S) then
          Result.Add(It);
    end);
end;

procedure THexagramWindow.ToggleBreakpoint(const APath: string; ALine: Int);
begin
  FBreakpoints.Toggle(APath, ALine);
  RefreshDecorations(APath);
  FDebug.BreakpointsChanged(APath);
  StoreSession();
end;

{ Breakpoint dots, and the execution point's arrow and line. }
procedure THexagramWindow.RefreshDecorations(const APath: string);
var
  Doc: TEditorDoc;
  Lines: TList<Int>;
  A: TLineDecorations;
  I, N: Int;
  Red, Blue: TColor;
begin
  Doc := FEditors.DocOf(APath);
  if Doc = nil then
    Exit;
  Red := TColor.FromHex('#db3b4b');
  Blue := TColor.FromHex('#3574f0');
  Lines := FBreakpoints.Lines(APath);
  N := Lines.Count;
  if (FExecPath = APath) and (FExecLine >= 0) then
    N := N + 1;
  SetLength(A, N);
  { A conditional breakpoint is amber. }
  for I := 0 to Lines.Count - 1 do
    if FBreakpoints.Condition(APath, Lines[I]) <> '' then
      A[I] := LineDecoration(Lines[I], ggDot, TColor.FromHex('#e5a50a'), TColor.FromHex('#00000000'))
    else
      A[I] := LineDecoration(Lines[I], ggDot, Red, TColor.FromHex('#00000000'));
  if N > Lines.Count then
    A[N - 1] := LineDecoration(FExecLine, ggArrow, Blue, Blue.WithAlpha(48));
  Doc.Editor.SetDecorations(A);
end;

{ A frame's file in the project: as given when it exists, else the
  project file of the same name (the compiler may record a bare name). }
function THexagramWindow.ResolveSource(const APath: string): string;
var
  I: Int;
  Name: string;
begin
  Result := '';
  if APath = '' then
    Exit;
  if IsAbsolutePath(APath) and FFs.Exists(APath) then
    Exit(APath);
  Name := BaseName(APath);
  for I := 0 to FFiles.Count - 1 do
    if BaseName(FFiles[I].Path) = Name then
      Exit(FFiles[I].Path);
end;

procedure THexagramWindow.ShowFrame(AIndex: Int);
var
  S: TDebugSession;
  Path, Old: string;
begin
  S := FDebug.Session();
  if (S = nil) or (AIndex < 0) or (AIndex >= S.Frames.Count) then
    Exit;
  Path := ResolveSource(S.Frames[AIndex].Path);
  Old := FExecPath;
  FExecPath := Path;
  FExecLine := S.Frames[AIndex].Line;
  if (Old <> '') and (Old <> Path) then
    RefreshDecorations(Old);
  if Path = '' then
    Exit;
  Jump(Path, FExecLine, 0);
  RefreshDecorations(Path);
end;

{ The values of a stop's own variables (not the globals), by name. }
function LocalValues(S: TDebugSession): TDictionary<string, string>;
var
  I: Int;
begin
  Result := TDictionary<string, string>.Create();
  for I := 0 to S.Variables.Count - 1 do
    if (S.Variables[I].Kind <> dvkGlobal) and
       not Result.ContainsKey(LowerCase(S.Variables[I].Name)) then
      Result[LowerCase(S.Variables[I].Name)] := S.Variables[I].Value;
end;

{ A value short enough to sit after a line. }
function Shortened(const AValue: string): string;
begin
  Result := AValue;
  if Length(Result) > 60 then
    Result := Copy(Result, 0, 57) + '...';
end;

{ Paused: after each line of the routine up to the stop, the values of
  the names used there (the parameters on the header's line). }
procedure THexagramWindow.RefreshInlineValues();
var
  S: TDebugSession;
  D: TEditorDoc;
  Vars: TDictionary<string, string>;
  Names: TList<TNameUse>;
  Notes: TDictionary<Int, string>;
  Seen: TList<string>;
  Text, Line_, V, Key, Path: string;
  I, Off, Col, Line, At, LastLine: Int;
begin
  S := FDebug.Session();
  if FNotesPath <> '' then
  begin
    D := FEditors.DocOf(FNotesPath);
    if D <> nil then
      D.Editor.ClearLineNotes();
    FNotesPath := '';
  end;
  if (S = nil) or (S.State <> dbsPaused) then
  begin
    FHoverValues.Clear();
    FHoverAsked.Clear();
    Exit;
  end;
  if (FExecPath = '') or (FExecLine < 0) then
    Exit;
  D := FEditors.DocOf(FExecPath);
  if (D = nil) or not IsPascalPath(D.Path) or (FExecLine >= D.Editor.LineCount()) then
    Exit;
  Path := D.Path;
  D.Editor.HoverText := function [Weak Self] (const APos: TCodePos; out AFrom, ATo: Int): string
    begin
      Result := '';
      AFrom := APos.Col;
      ATo := APos.Col;
      if Self <> nil then
        Result := Self.HoverValue(Path, APos, AFrom, ATo);
    end;
  Vars := LocalValues(S);
  if Vars.Count = 0 then
    Exit;
  { The stop: its line's first word. }
  Line_ := D.Editor.Line(FExecLine);
  Col := 0;
  while (Col < Length(Line_)) and ((Line_[Col] = 32) or (Line_[Col] = 9)) do
    Col := Col + 1;
  Text := D.Editor.Text;
  Off := OffsetOfPos(D.Editor, CodePos(FExecLine, Col));
  Names := InlineNames(TreeOf(D), Text, Off);
  Notes := TDictionary<Int, string>.Create();
  Seen := TList<string>.Create();
  Line := 0;
  At := 0;
  LastLine := -1;
  for I := 0 to Names.Count - 1 do
  begin
    while At < Names[I].Offset do
    begin
      if Text[At] = 10 then
        Line := Line + 1;
      At := At + 1;
    end;
    if Line <> LastLine then
    begin
      Seen.Clear();
      LastLine := Line;
    end;
    Key := LowerCase(Names[I].Name);
    if (Seen.IndexOf(Key) >= 0) or not Vars.TryGetValue(Key, V) then
      Continue;
    Seen.Add(Key);
    if Notes.ContainsKey(Line) then
      Notes[Line] := Notes[Line] + ', ' + Names[I].Name + ' = ' + Shortened(V)
    else
      Notes[Line] := Names[I].Name + ' = ' + Shortened(V);
  end;
  for Line in Notes.Keys() do
    D.Editor.SetLineNote(Line, Notes[Line]);
  FNotesPath := D.Path;
end;

{ Paused, the value of the expression under the pointer in the stopped
  file: a variable's at once, anything else from the adapter (asked once
  per stop; the tooltip is refreshed when the answer comes). }
function THexagramWindow.HoverValue(const APath: string; const APos: TCodePos; var AFrom, ATo: Int): string;
var
  S: TDebugSession;
  D: TEditorDoc;
  Off, St, Len, LineStart: Int;
  Text, Expr, Key, V: string;
  Vars: TDictionary<string, string>;
begin
  Result := '';
  S := FDebug.Session();
  if (S = nil) or (S.State <> dbsPaused) or (APath <> FExecPath) then
    Exit;
  D := FEditors.DocOf(APath);
  if D = nil then
    Exit;
  Off := OffsetOfPos(D.Editor, APos);
  if not ExpressionAt(TreeOf(D), Off, St, Len) then
    Exit;
  Text := D.Editor.Text;
  LineStart := Off - APos.Col;
  AFrom := St - LineStart;
  if AFrom < 0 then
    AFrom := 0;
  ATo := St + Len - LineStart;
  if ATo > Length(D.Editor.Line(APos.Line)) then
    ATo := Length(D.Editor.Line(APos.Line));
  Expr := Copy(Text, St, Len);
  Vars := LocalValues(S);
  if Vars.TryGetValue(LowerCase(Expr), V) then
    Exit(Expr + ' = ' + V);
  Key := IntToStr(S.StopId) + ':' + Expr;
  if FHoverValues.TryGetValue(Key, V) then
  begin
    if V <> '' then
      Result := Expr + ' = ' + V;
    Exit;
  end;
  if FHoverAsked.IndexOf(Key) >= 0 then
    Exit;
  FHoverAsked.Add(Key);
  S.EvaluateFor(Expr, 'hover', procedure [Weak Self] (const AResult: string; AOk: Boolean)
    begin
      if Self = nil then
        Exit;
      if AOk then
        Self.FHoverValues[Key] := AResult
      else
        Self.FHoverValues[Key] := '';
      Self.RefreshTooltip();
    end);
end;

procedure THexagramWindow.ClearExecutionPoint();
var
  Old: string;
begin
  Old := FExecPath;
  FExecPath := '';
  FExecLine := -1;
  if Old <> '' then
    RefreshDecorations(Old);
end;

procedure THexagramWindow.RunAllTests();
var
  Modules: TList<TModule>;
begin
  Modules := ModulesWithTests(FProject, FFs);
  if Modules.Count = 0 then
  begin
    FStatus.SetField(0, 'No module has tests');
    Exit;
  end;
  FEditors.SaveAll();
  ShowBottom(4);
  FTests.RunTests(Modules);
end;

{ Open the test's method: 'procedure Suite.Test' in its module's test
  sources, else the first file that names the suite. }
procedure THexagramWindow.OpenTest(const AOutcome: TRunnerOutcome);
var
  M: TModule;
  I, J: Int;
  Text, Needle: string;
  Lines: TList<string>;
begin
  M := FProject.FindModule(AOutcome.Module);
  if M = nil then
    Exit;
  Needle := LowerCase('procedure ' + AOutcome.Suite + '.' + AOutcome.Test);
  for I := 0 to FFiles.Count - 1 do
  begin
    if not StartsStr(M.TestRoot + '/', FFiles[I].Path) then
      Continue;
    try
      Text := FFs.ReadText(FFiles[I].Path);
    except
      on E: EFileError do
        Continue;
    end;
    Lines := SplitLines(Text);
    for J := 0 to Lines.Count - 1 do
      if StartsStr(Needle, LowerCase(Trim(Lines[J]))) then
      begin
        Jump(FFiles[I].Path, J, 0);
        Exit;
      end;
  end;
end;

procedure THexagramWindow.ShowBuildFailure(const AResult: TProcessResult);
begin
  FBuild.ShowResult('Build', AResult, ParseDiagnostics(AllOutput(AResult), FProject, FFiles));
  ShowBottom(1);
  FStatus.SetField(0, FBuild.Summary.Text);
end;

procedure THexagramWindow.RunBuild(const AGoal, ATitle: string);
var
  Title: string;
begin
  if (FBuildTool = nil) or (FBuildJob <> nil) then
    Exit;
  FEditors.SaveAll();
  ShowBottom(1);
  FBuild.ShowRunning(ATitle);
  FStatus.SetField(0, ATitle + '…');
  Title := ATitle;
  FBuildJob := TBuildJob.Create(FBuildTool, Backend(), FProject.ProjectFile, AGoal, '',
    procedure [Weak Self] (const AResult: TProcessResult)
    begin
      if Self = nil then
        Exit;
      Self.FBuildJob.WaitFor();
      Self.FBuildJob := nil;
      Self.FBuild.ShowResult(Title, AResult, ParseDiagnostics(AllOutput(AResult), Self.FProject, Self.FFiles));
      Self.FStatus.SetField(0, Self.FBuild.Summary.Text);
    end);
end;

function THexagramWindow.FileItems(const APattern: string): TChooserItems;
var
  Scores: TList<Int>;
  It: TChooserItem;
  S, I: Int;
begin
  Result := TChooserItems.Create();
  Scores := TList<Int>.Create();
  for I := 0 to FFiles.Count - 1 do
    if MatchItem(APattern, BaseName(FFiles[I].Path), FFiles[I].Owner + '/' + ParentDir(FFiles[I].RelativePath),
      FFiles[I].Path, FileIcon(FFiles[I].Path), It, S) then
    begin
      { Project files before library sources of equal rank. }
      if not FFiles[I].ReadOnly then
        S := S + 1;
      Result.Add(It);
      Scores.Add(S);
    end;
  SortByScore(Result, Scores);
  while Result.Count > 200 do
    Result.Delete(Result.Count - 1);
end;

{ The active file's declarations, in file order while nothing is typed. }
function THexagramWindow.StructureItems(const APattern: string): TChooserItems;
var
  Scores: TList<Int>;
  It: TChooserItem;
  S, I: Int;
  D: TEditorDoc;
  Items: TList<TOutlineItem>;
  Owner, IconName: string;
begin
  Result := TChooserItems.Create();
  D := FEditors.Active();
  if D = nil then
    Exit;
  Items := Outline(TreeOf(D));
  Scores := TList<Int>.Create();
  Owner := '';
  for I := 0 to Items.Count - 1 do
  begin
    if Items[I].Depth = 0 then
      Owner := Items[I].Name;
    IconName := OutlineIcon(Items[I]);
    if Items[I].Depth > 0 then
      It.Detail := Owner + Items[I].Detail
    else
      It.Detail := Items[I].Detail;
    if MatchItem(APattern, Items[I].Name, It.Detail, 'offset:' + IntToStr(Items[I].Offset), Icon(IconName), It, S) then
    begin
      Result.Add(It);
      Scores.Add(S);
    end;
  end;
  if APattern <> '' then
    SortByScore(Result, Scores);
end;

{ Put the caret at AOffset of the active file, as a navigation. }
procedure THexagramWindow.JumpToOffset(AOffset: Int);
var
  D: TEditorDoc;
  Text: string;
  I, Line, Col: Int;
begin
  D := FEditors.Active();
  if D = nil then
    Exit;
  Text := D.Editor.Text;
  Line := 0;
  Col := 0;
  for I := 0 to AOffset - 1 do
    if I >= Length(Text) then
      Break
    else if Text[I] = 10 then
    begin
      Line := Line + 1;
      Col := 0;
    end
    else
      Col := Col + 1;
  Jump(D.Path, Line, Col);
end;

function THexagramWindow.ActionItems(const APattern: string): TChooserItems;
var
  Scores: TList<Int>;
  It: TChooserItem;
  S, I: Int;
  A: TUiAction;
begin
  Result := TChooserItems.Create();
  Scores := TList<Int>.Create();
  for I := 0 to FActions.Count() - 1 do
  begin
    A := FActions.Item(I);
    if MatchItem(APattern, A.Text, BindingText(FKeymap, A.Id, IsMacStyle()), 'action:' + A.Id, nil, It, S) then
    begin
      Result.Add(It);
      Scores.Add(S);
    end;
  end;
  SortByScore(Result, Scores);
end;

procedure THexagramWindow.ShowChooser(const ATitle, APlaceholder: string; AProvider: TChooserProvider);
var
  C: TChooserPopup;
  Initial: string;
  D: TEditorDoc;
begin
  Initial := '';
  D := FEditors.Active();
  if (D <> nil) and (Pos(#10, D.Editor.SelectedText()) < 0) then
    Initial := D.Editor.SelectedText();
  C := TChooserPopup.Create(ATitle, APlaceholder, AProvider,
    procedure [Weak Self] (const AItem: TChooserItem)
    var
      Rest: string;
      Colon, Line: Int;
    begin
      if Self = nil then
        Exit;
      if Pos('action:', AItem.Key) = 0 then
        Self.RunAction(Copy(AItem.Key, 7, Length(AItem.Key) - 7))
      else if Pos('debug:', AItem.Key) = 0 then
        Self.DebugConfig(FindRunConfig(Self.RunConfigs(), Copy(AItem.Key, 6, Length(AItem.Key) - 6)))
      else if Pos('offset:', AItem.Key) = 0 then
        Self.JumpToOffset(StrToIntDef(Copy(AItem.Key, 7, Length(AItem.Key) - 7), 0))
      else if Pos('line:', AItem.Key) = 0 then
      begin
        Rest := Copy(AItem.Key, 5, Length(AItem.Key) - 5);
        Colon := Pos(':', Rest);
        Line := StrToIntDef(Copy(Rest, 0, Colon), 0);
        Rest := Copy(Rest, Colon + 1, Length(Rest) - Colon - 1);
        Colon := Pos(':', Rest);
        Self.Jump(Copy(Rest, Colon + 1, Length(Rest) - Colon - 1), Line, StrToIntDef(Copy(Rest, 0, Colon), 0));
      end
      else if Pos('symbol:', AItem.Key) = 0 then
      begin
        Rest := Copy(AItem.Key, 7, Length(AItem.Key) - 7);
        Colon := Pos(':', Rest);
        Self.Jump(Copy(Rest, Colon + 1, Length(Rest) - Colon - 1), -1, 0);
        Self.JumpToOffset(StrToIntDef(Copy(Rest, 0, Colon), 0));
      end
      else if Pos('run:', AItem.Key) = 0 then
        Self.RunConfig(FindRunConfig(Self.RunConfigs(), Copy(AItem.Key, 4, Length(AItem.Key) - 4)))
      else if AItem.Key <> '' then
        Self.Jump(AItem.Key, -1, 0);
    end);
  C.ShowIn(Self, Initial);
end;

{ ------------------------------------------------------------------------
  The main toolbar, below the menu bar (as IntelliJ IDEA's): the project
  switcher on the left; Build, the run configuration, Run, Debug, Stop
  and the settings cog on the right.
  ------------------------------------------------------------------------ }

procedure TMainToolBar.Describe(ANode: TSemanticNode);
begin
  inherited Describe(ANode);
  ANode.Name := 'Main toolbar';
end;

procedure THexagramWindow.BuildToolBar(ARoot: TWidget);
var
  Bar: TMainToolBar;
  Spacer: TWidget;
begin
  Bar := TMainToolBar.Create(ARoot);
  FProjectSwitch := Bar.AddButton(FProject.Name);
  FProjectSwitch.Icon := Icon('project');
  FProjectSwitch.DropDown := True;
  FProjectSwitch.Tooltip := 'Recent projects';
  FProjectSwitch.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ShowProjectMenu(); end);
  Spacer := TWidget.Create(Bar);
  Spacer.Layout.Stretch := 1;
  FToolBuild := Bar.AddButton('Build Project');
  FToolBuild.Icon := Icon('build');
  FToolBuild.IconOnly := True;
  FToolBuild.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.RunAction('build.buildProject'); end);
  FConfigButton := Bar.AddButton('Add Configuration…');
  FConfigButton.DropDown := True;
  FConfigButton.Tooltip := 'Run/Debug configuration';
  FConfigButton.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ShowRunConfigMenu(); end);
  FToolRun := Bar.AddButton('Run');
  FToolRun.Icon := Icon('run');
  FToolRun.IconOnly := True;
  FToolRun.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.RunAction('run.run'); end);
  FToolDebug := Bar.AddButton('Debug');
  FToolDebug.Icon := Icon('debug');
  FToolDebug.IconOnly := True;
  FToolDebug.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.RunAction('run.debug'); end);
  FToolStop := Bar.AddButton('Stop');
  FToolStop.Icon := Icon('stop');
  FToolStop.IconOnly := True;
  FToolStop.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.RunAction('run.stop'); end);
  Bar.AddSeparator();
  FToolSettings := Bar.AddButton('IDE and Project Settings');
  FToolSettings.Icon := Icon('settings');
  FToolSettings.IconOnly := True;
  FToolSettings.DropDown := True;
  FToolSettings.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ShowSettingsMenu(); end);
end;

{ AText with the action's shortcut, as a menu shows it. }
function THexagramWindow.ToolTip(const AText, AActionId: string): string;
var
  K: string;
begin
  K := BindingText(FKeymap, AActionId, IsMacStyle());
  if K = '' then
    Result := AText
  else
    Result := AText + ' (' + K + ')';
end;

procedure THexagramWindow.UpdateToolBar();
var
  Name: string;
begin
  if FConfigButton = nil then
    Exit;
  Name := SelectedRunConfig();
  FProjectSwitch.Text := FProject.Name;
  if Name = '' then
  begin
    FConfigButton.Text := 'Add Configuration…';
    FToolRun.Text := 'Run';
    FToolDebug.Text := 'Debug';
  end
  else
  begin
    FConfigButton.Text := Name;
    FToolRun.Text := 'Run ''' + Name + '''';
    FToolDebug.Text := 'Debug ''' + Name + '''';
  end;
  FToolBuild.Tooltip := ToolTip('Build Project', 'build.buildProject');
  FToolRun.Tooltip := ToolTip(FToolRun.Text, 'run.run');
  FToolDebug.Tooltip := ToolTip(FToolDebug.Text, 'run.debug');
  FToolStop.Tooltip := ToolTip('Stop', 'run.stop');
  FToolSettings.Tooltip := 'IDE and Project Settings';
end;

{ The configuration Run and Debug use: the one chosen last, else the first. }
function THexagramWindow.SelectedRunConfig(): string;
var
  C: TRunConfigs;
begin
  C := RunConfigs();
  if (FLastRun <> '') and (FindRunConfig(C, FLastRun) <> nil) then
    Exit(FLastRun);
  if C.Count > 0 then
    Result := C[0].Name
  else
    Result := '';
end;

procedure THexagramWindow.SelectRunConfig(const AName: string);
begin
  FLastRun := AName;
  UpdateToolBar();
end;

function THexagramWindow.SelectConfigAction(const AName: string): TProc;
begin
  Result := procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.SelectRunConfig(AName);
    end;
end;

function THexagramWindow.OpenRecentAction(const AFile: string): TProc;
begin
  Result := procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.OpenProject(AFile);
    end;
end;

function THexagramWindow.KeymapAction(const AId: string): TProc;
begin
  Result := procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.UseKeymap(AId);
    end;
end;

function THexagramWindow.ShowRunConfigMenu(): TMenuPopup;
var
  M: TMenu;
  C: TRunConfigs;
  I: Int;
  It: TMenuItem;
  Sel: string;
begin
  M := TMenu.Create('Run configurations');
  C := RunConfigs();
  Sel := SelectedRunConfig();
  if C.Count > 0 then
  begin
    It := M.Add('PasBuild');
    It.Enabled := False;
    for I := 0 to C.Count - 1 do
    begin
      It := M.Add(C[I].Name, SelectConfigAction(C[I].Name));
      It.Checkable := True;
      It.Checked := C[I].Name = Sel;
    end;
    M.AddSeparator();
  end;
  It := M.Add('Edit Configurations…', procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.EditRunConfigs();
    end);
  It.SetShortcutText(BindingText(FKeymap, 'run.editConfigs', IsMacStyle()));
  Result := ShowDropDownMenu(FConfigButton, M);
end;

function THexagramWindow.ShowProjectMenu(): TMenuPopup;
var
  M: TMenu;
  I: Int;
  Own, Dir: string;
  Any: Boolean;
  It: TMenuItem;
begin
  M := TMenu.Create('Projects');
  Own := ProjectFileName();
  Any := False;
  for I := 0 to FSettings.RecentProjects.Count - 1 do
    if FSettings.RecentProjects[I] <> Own then
    begin
      Dir := ParentDir(FSettings.RecentProjects[I]);
      M.Add(BaseName(Dir) + ' — ' + Dir, OpenRecentAction(FSettings.RecentProjects[I]));
      Any := True;
    end;
  if Any then
    M.AddSeparator();
  It := M.Add('Open Project…', procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ChooseProject();
    end);
  It.SetShortcutText(BindingText(FKeymap, 'file.openProject', IsMacStyle()));
  Result := ShowDropDownMenu(FProjectSwitch, M);
end;

function THexagramWindow.ShowSettingsMenu(): TMenuPopup;
var
  M, Sub: TMenu;
  Ids: TList<string>;
  I: Int;
  It: TMenuItem;
begin
  M := TMenu.Create('Settings');
  It := M.Add('Settings…', procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ShowSettings();
    end);
  It.SetShortcutText(BindingText(FKeymap, 'file.settings', IsMacStyle()));
  Sub := M.AddSubMenu('Keymap');
  Ids := BundledKeymapIds();
  for I := 0 to Ids.Count - 1 do
  begin
    It := Sub.Add(BundledKeymap(Ids[I]).Name, KeymapAction(Ids[I]));
    It.Checkable := True;
    It.Checked := Ids[I] = FKeymapId;
  end;
  Result := ShowDropDownMenu(FToolSettings, M);
end;

function THexagramWindow.ShowSettings(): TSettingsDialog;
begin
  Result := ShowSettingsDialog(Self, FSettings, FKeymapId,
    procedure [Weak Self] (ASettings: TIdeSettings; const AKeymapId: string)
    begin
      if Self = nil then
        Exit;
      Self.FSettings.Assign(ASettings);
      Self.SaveIdeSettings();
      Self.ApplyAppearance();
      if (AKeymapId <> '') and (AKeymapId <> Self.FKeymapId) then
        Self.UseKeymap(AKeymapId);
    end);
end;

{ ------------------------------------------------------------------------
  IDE settings and opening another project
  ------------------------------------------------------------------------ }

procedure THexagramWindow.UseSettings(ASettings: TIdeSettings; const APath: string);
begin
  FSettings := ASettings;
  FSettingsPath := APath;
  ApplyAppearance();
  FSettings.AddRecentProject(ProjectFileName());
  SaveIdeSettings();
end;

{ The theme belongs to the application, so every open window repaints
  in it. }
var
  { The accent colour last put on the theme ('' for the theme's own); it
    belongs to the application, as the theme does. }
  GAppliedAccent: string;

{ AColour as the theme's accent, with what follows it: the focus ring (the
  accent, translucent), the selection (a tint of it over the light and dark
  backgrounds) and links. }
procedure UseAccent(ATheme: TTheme; const AColour: TColor);
var
  White, Black: TColor;
begin
  White := TColor.FromHex('#ffffff');
  Black := TColor.FromHex('#1e1f22');
  ATheme.SetColor(crAccent, AColour, AColour);
  ATheme.SetColor(crFocusRing, AColour.WithAlpha($99), AColour.WithAlpha($aa));
  ATheme.SetColor(crSelection, White.Mix(AColour, 0.25), Black.Mix(AColour, 0.45));
  ATheme.SetColor(crLink, AColour, AColour.Mix(White, 0.25));
end;

procedure THexagramWindow.ApplyAppearance();
var
  I: Int;
  Sys: TSystemSettings;
  Dark, Contrast: Boolean;
  Accent: TColor;
begin
  if FSettings = nil then
    Exit;
  Sys := Self.Application.Platform.Settings();
  ResolveAppearance(FSettings.Appearance, Sys.DarkMode, Sys.HighContrast, Dark, Contrast);
  if (CurrentTheme().Dark = Dark) and ((CurrentTheme() is THighContrastTheme) = Contrast) and
     (GAppliedAccent = FSettings.AccentColour) then
    Exit;
  { A new theme for another kind, or for the theme's own accent back. }
  if ((CurrentTheme() is THighContrastTheme) <> Contrast) or
     ((GAppliedAccent <> '') and (FSettings.AccentColour = '')) then
    if Contrast then
      SetCurrentTheme(THighContrastTheme.Create())
    else
      SetCurrentTheme(TTheme.Create());
  CurrentTheme().Dark := Dark;
  if (FSettings.AccentColour <> '') and TColor.TryFromHex(FSettings.AccentColour, Accent) then
    UseAccent(CurrentTheme(), Accent);
  GAppliedAccent := FSettings.AccentColour;
  UseDarkIcons(Dark);
  for I := 0 to Self.Application.WindowCount() - 1 do
    Self.Application.Window(I).InvalidateAll();
end;

procedure THexagramWindow.SaveIdeSettings();
begin
  if FSettingsPath = '' then
    Exit;
  try
    SaveSettings(FFs, FSettingsPath, FSettings);
  except
    on E: EFileError do
      FStatus.SetField(0, 'Settings not saved: ' + E.Message);
  end;
end;

function THexagramWindow.ProjectFileName(): string;
begin
  if FProject.ProjectFile <> '' then
    Result := FProject.ProjectFile
  else
    Result := JoinPath(FProject.ProjectDir, 'project.xml');
end;

function THexagramWindow.OpenProject(const AFile: string): TDialog;
var
  F: string;
begin
  Result := nil;
  F := AFile;
  if not EndsStr('.xml', LowerCase(F)) then
    F := JoinPath(F, 'project.xml');
  if F = ProjectFileName() then
    Exit;
  case FSettings.OpenProject of
    opSameWindow: OpenProjectIn(F, True);
    opNewWindow: OpenProjectIn(F, False);
    opAsk: Result := AskWhereToOpen(F);
  end;
end;

{ Open Project, set to ask each time: this window or a new one, and
  optionally remember the answer. }
function THexagramWindow.AskWhereToOpen(const AFile: string): TDialog;
var
  L: TLabel;
  Remember: TCheckBox;
begin
  Result := TDialog.Create('Open Project');
  L := TLabel.Create(Result.Content(), 'Open ''' + BaseName(ParentDir(AFile)) +
    ''' in this window, or in a new one?');
  L.Layout.HAlign := alStart;
  Remember := TCheckBox.Create(Result.Content(), 'Remember my choice');
  Result.AddButton('Cancel', drCancel);
  Result.AddButton('New Window', drNo);
  Result.AddButton('This Window', drYes, True);
  Result.OnResult := procedure [Weak Self] (AResult: TDialogResult)
    begin
      if (Self = nil) or (AResult = drCancel) then
        Exit;
      if Remember.Checked then
      begin
        if AResult = drYes then
          Self.FSettings.OpenProject := opSameWindow
        else
          Self.FSettings.OpenProject := opNewWindow;
        Self.SaveIdeSettings();
      end;
      Self.OpenProjectIn(AFile, AResult = drYes);
    end;
  Result.ShowIn(Self);
end;

{ The composition root opens AFile; this window then closes when it was
  to be replaced, and stays when the other project did not open. }
procedure THexagramWindow.OpenProjectIn(const AFile: string; AReplace: Boolean);
begin
  if FOnOpenProject = nil then
    Exit;
  if FOnOpenProject(AFile) and AReplace then
    Close();
end;

function THexagramWindow.EditRunConfigs(): TRunConfigDialog;
begin
  Result := ShowRunConfigDialog(Self, FProject, RunConfigs(), FLastRun,
    procedure [Weak Self] (AConfigs: TRunConfigs)
    begin
      if Self <> nil then
      begin
        SaveRunConfigs(Self.FFs, Self.FProject, AConfigs);
        Self.UpdateToolBar();
      end;
    end,
    procedure [Weak Self] (const AName: string; ADebug: Boolean)
    begin
      if Self = nil then
        Exit;
      if ADebug then
        Self.DebugConfig(FindRunConfig(Self.RunConfigs(), AName))
      else
        Self.RunConfig(FindRunConfig(Self.RunConfigs(), AName));
    end);
end;

procedure THexagramWindow.ChooseProject();
begin
  ShowFileDialog(Self, fdOpen, 'Open Project', ParentDir(FProject.ProjectDir), '*.xml',
    procedure [Weak Self] (AOk: Boolean; const APath: string)
    begin
      if (Self <> nil) and AOk then
        Self.OpenProject(APath);
    end);
end;

function THexagramWindow.ChooseFile(): TFileDialog;
var
  Dir: string;
begin
  if FEditors.Active() <> nil then
    Dir := ParentDir(FEditors.Active().Path)
  else
    Dir := FProject.ProjectDir;
  Result := ShowFileDialog(Self, fdOpen, 'Open File', Dir, '*',
    procedure [Weak Self] (AOk: Boolean; const APath: string)
    begin
      if (Self <> nil) and AOk then
        Self.OpenFile(APath);
    end);
end;

procedure THexagramWindow.OpenFile(const APath: string);
begin
  Jump(APath, 0, 0);
end;

procedure THexagramWindow.RunToCursor();
var
  D: TEditorDoc;
begin
  D := FEditors.Active();
  if D <> nil then
    FDebug.RunToCursor(D.Path, D.Editor.Caret.Line);
end;

function THexagramWindow.EditBreakpointCondition(): TInputDialog;
var
  D: TEditorDoc;
  Path: string;
  Line: Int;
begin
  Result := nil;
  D := FEditors.Active();
  if D = nil then
    Exit;
  Path := D.Path;
  Line := D.Editor.Caret.Line;
  Result := InputQuery(Self, 'Breakpoint Condition',
    'Stop at line ' + IntToStr(Line + 1) + ' only when (empty for always)',
    FBreakpoints.Condition(Path, Line),
    procedure [Weak Self] (AOk: Boolean; const AText: string)
    begin
      if (Self = nil) or not AOk then
        Exit;
      Self.FBreakpoints.SetCondition(Path, Line, Trim(AText));
      Self.RefreshDecorations(Path);
      Self.FDebug.BreakpointsChanged(Path);
      Self.StoreSession();
    end);
end;

function THexagramWindow.NewWatch(): TInputDialog;
begin
  Result := InputQuery(Self, 'New Watch', 'Expression', '',
    procedure [Weak Self] (AOk: Boolean; const AText: string)
    begin
      if (Self <> nil) and AOk and (Trim(AText) <> '') then
      begin
        Self.FDebug.AddWatch(Trim(AText));
        Self.ShowBottom(3);
      end;
    end);
end;

function THexagramWindow.NewTargetDir(AFromTree: Boolean): string;
var
  D: TEditorDoc;
begin
  if AFromTree and FTree.HasFocus() then
  begin
    Result := FTree.NewDirOfRow(FTree.CurrentRow());
    Exit;
  end;
  D := FEditors.Active();
  if D <> nil then
    Result := ParentDir(D.Path)
  else
    Result := FProject.ProjectDir;
end;

function THexagramWindow.ShowNewMenu(const ADir: string): TMenuPopup;
var
  M: TMenu;
begin
  Result := nil;
  if ADir = '' then
    Exit;
  M := TMenu.Create('New');
  AddNewItems(M, FProject, ADir, procedure [Weak Self] (AKind: TNewKind; const AWhere: string)
    begin
      if Self <> nil then
        Self.NewElement(AKind, AWhere);
    end);
  if FTree.HasFocus() then
    Result := ShowContextMenu(FTree, M, FTree.RowMenuPoint(FTree.CurrentRow()))
  else
    Result := ShowContextMenu(FEditors, M, PointF(FEditors.Bounds.Width / 3, FEditors.Bounds.Height / 4));
end;

function THexagramWindow.ShowTreeMenu(ARow: Int): TMenuPopup;
var
  M: TMenu;
  Dir: string;
begin
  Result := nil;
  Dir := FTree.NewDirOfRow(ARow);
  if Dir = '' then
    Exit;
  M := TMenu.Create('Project');
  AddNewItems(M.AddSubMenu('New'), FProject, Dir, procedure [Weak Self] (AKind: TNewKind; const AWhere: string)
    begin
      if Self <> nil then
        Self.NewElement(AKind, AWhere);
    end);
  if ARow < 0 then
    Result := ShowContextMenu(FTree, M, FTree.ContextPoint)
  else
    Result := ShowContextMenu(FTree, M, FTree.RowMenuPoint(ARow));
end;

function THexagramWindow.NewElement(AKind: TNewKind; const ADir: string): TNewElementDialog;
var
  D: TNewElementDialog;
begin
  D := TNewElementDialog.Create(FFs, AKind, ADir);
  D.OnResult := procedure [Weak Self] (AResult: TDialogResult)
    begin
      if (Self <> nil) and (AResult = drOK) then
        Self.CreateElement(D.Kind, D.Dir, D.Path);
    end;
  D.ShowIn(Self);
  Result := D;
end;

procedure THexagramWindow.CreateElement(AKind: TNewKind; const ADir, APath: string);
var
  T: TNewFileText;
begin
  try
    T := CreateNewElement(FFs, FProject.ProjectDir, AKind, APath, LocalNow(SystemOffset()).Date.Year);
  except
    on E: EFileError do
    begin
      ShowMessage(Self, 'New ' + NewKindTitle(AKind), E.Message, [dbOK], nil);
      Exit;
    end;
  end;
  FTree.RefreshDir(ADir);
  FTree.Reveal(APath);
  if AKind = nkDirectory then
    Exit;
  FFiles := CollectProjectFiles(FProject, FFs);
  Jump(APath, T.CaretLine, T.CaretCol);
end;

procedure THexagramWindow.GoToLine();
var
  D: TEditorDoc;
begin
  D := FEditors.Active();
  if D = nil then
    Exit;
  InputQuery(Self, 'Go to Line', 'Line', IntToStr(D.Editor.Caret.Line + 1),
    procedure [Weak Self] (AOk: Boolean; const AText: string)
    var
      N: Int;
    begin
      if (Self = nil) or not AOk or (Self.FEditors.Active() = nil) then
        Exit;
      N := StrToIntDef(Trim(AText), 0);
      if N > 0 then
        Self.Jump(Self.FEditors.Active().Path, N - 1, 0);
    end);
end;

function THexagramWindow.RunAction(const AId: string): Boolean;
begin
  Result := FActions.Execute(AId);
end;

{ The active editor's single-line selection, to seed a search. }
function THexagramWindow.SelectionPattern(): string;
var
  Doc: TEditorDoc;
begin
  Result := '';
  Doc := FEditors.Active();
  if (Doc <> nil) and (Pos(#10, Doc.Editor.SelectedText()) < 0) then
    Result := Doc.Editor.SelectedText();
end;

procedure THexagramWindow.FindInFile(AReplace: Boolean);
var
  Doc: TEditorDoc;
begin
  Doc := FEditors.Active();
  if Doc <> nil then
    Doc.FindBar.Start(AReplace, SelectionPattern());
end;

{ F3 / Shift+F3: step through the hits; with the bar closed, reopen it on
  its last pattern. }
procedure THexagramWindow.FindAgain(AForward: Boolean);
var
  Doc: TEditorDoc;
begin
  Doc := FEditors.Active();
  if Doc = nil then
    Exit;
  if Doc.FindBar.Visible then
    Doc.FindBar.FindNext(AForward)
  else if Doc.FindBar.Pattern.Text <> '' then
  begin
    Doc.FindBar.Start(False, '');
    FocusWidget(Doc.Editor, False);
  end;
end;

{ Escape: close the active editor's find bar, else return to the editor. }
procedure THexagramWindow.FocusEditor();
var
  Doc: TEditorDoc;
begin
  Doc := FEditors.Active();
  if Doc = nil then
    Exit;
  if Doc.FindBar.Visible then
    Doc.FindBar.Close()
  else
    FocusWidget(Doc.Editor, False);
end;

procedure THexagramWindow.RegisterActions();
begin
  FActions.Add('navigate.searchEverywhere', 'Search Everywhere', procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ShowChooser('Search Everywhere', 'Files, symbols and actions',
          function (const APattern: string): TChooserItems
          var
            A: TChooserItems;
            I: Int;
          begin
            Result := Self.FileItems(APattern);
            if APattern <> '' then
            begin
              A := Self.SymbolItems(APattern, False);
              for I := 0 to A.Count - 1 do
                if I < 30 then
                  Result.Add(A[I]);
            end;
            A := Self.ActionItems(APattern);
            for I := 0 to A.Count - 1 do
              Result.Add(A[I]);
          end);
    end);
  FActions.Add('find.highlightUsages', 'Highlight Usages in File', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.UpdateUsageMarks();
    end);
  FActions.Add('navigate.typeHierarchy', 'Type Hierarchy', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowTypeHierarchy();
    end);
  FActions.Add('navigate.superMethod', 'Go to Super Method', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.GoToSuperMethod();
    end);
  FActions.Add('find.showUsages', 'Show Usages', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowUsagesAtCaret();
    end);
  FActions.Add('find.usages', 'Find Usages', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FindUsagesAtCaret();
    end);
  FActions.Add('navigate.gotoClass', 'Go to Class…', procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ShowChooser('Classes', 'Type a class name',
          function (const APattern: string): TChooserItems
          begin
            Result := Self.SymbolItems(APattern, True);
          end);
    end);
  FActions.Add('navigate.gotoSymbol', 'Go to Symbol…', procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ShowChooser('Symbols', 'Type a symbol name (Type.member for a member)',
          function (const APattern: string): TChooserItems
          begin
            Result := Self.SymbolItems(APattern, False);
          end);
    end);
  FActions.Add('navigate.gotoFile', 'Go to File…', procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ShowChooser('Files', 'Type a file name',
          function (const APattern: string): TChooserItems
          begin
            Result := Self.FileItems(APattern);
          end);
    end);
  FActions.Add('code.commentLine', 'Comment with Line Comment', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.CommentLines();
    end);
  FActions.Add('code.commentBlock', 'Comment with Block Comment', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.CommentBlock();
    end);
  FActions.Add('code.fold', 'Collapse', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FoldAtCaret(True);
    end);
  FActions.Add('code.unfold', 'Expand', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FoldAtCaret(False);
    end);
  FActions.Add('code.foldAll', 'Collapse All', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FoldEverything(True);
    end);
  FActions.Add('code.unfoldAll', 'Expand All', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FoldEverything(False);
    end);
  FActions.Add('code.extendSelection', 'Extend Selection', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.GrowSelection();
    end);
  FActions.Add('code.shrinkSelection', 'Shrink Selection', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.NarrowSelection();
    end);
  FActions.Add('pascal.declarationImplementation', 'Jump between Declaration and Implementation', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.GoToCounterpart();
    end);
  FActions.Add('navigate.declaration', 'Go to Declaration', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.GoToDeclaration();
    end);
  FActions.Add('navigate.implementation', 'Go to Implementation', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.GoToImplementation();
    end);
  FActions.Add('toolwindow.structure', 'Structure Tool Window', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ToggleStructure();
    end);
  FActions.Add('navigate.fileStructure', 'File Structure', procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.FEditors.Active() <> nil) then
        Self.ShowChooser('File Structure', 'Type a name',
          function (const APattern: string): TChooserItems
          begin
            Result := Self.StructureItems(APattern);
          end);
    end);
  FActions.Add('navigate.findAction', 'Find Action…', procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ShowChooser('Actions', 'Type an action name',
          function (const APattern: string): TChooserItems
          begin
            Result := Self.ActionItems(APattern);
          end);
    end);
  FActions.Add('navigate.callHierarchy', 'Call Hierarchy', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowCallHierarchy();
    end);
  FActions.Add('navigate.navigationBar', 'Navigation Bar', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowNavigationBar();
    end);
  FActions.Add('navigate.recentLocations', 'Recent Locations', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowRecentLocations();
    end);
  FActions.Add('navigate.recentFiles', 'Recent Files', procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ShowChooser('Recent Files', '',
          function (const APattern: string): TChooserItems
          var
            R: TList<string>;
            It: TChooserItem;
            I, S: Int;
          begin
            Result := TChooserItems.Create();
            R := Self.FEditors.RecentFiles();
            for I := 0 to R.Count - 1 do
              if MatchItem(APattern, BaseName(R[I]), ParentDir(R[I]), R[I], FileIcon(R[I]), It, S) then
                Result.Add(It);
          end);
    end);
  FActions.Add('navigate.back', 'Back', procedure [Weak Self] ()
    var
      Cur, T: TLocation;
    begin
      if (Self <> nil) and Self.CurrentLocation(Cur) and Self.FHistory.Back(Cur, T) then
        Self.FEditors.Open(T.Path, T.Line, T.Col);
    end);
  FActions.Add('navigate.forward', 'Forward', procedure [Weak Self] ()
    var
      Cur, T: TLocation;
    begin
      if (Self <> nil) and Self.CurrentLocation(Cur) and Self.FHistory.Forward(Cur, T) then
        Self.FEditors.Open(T.Path, T.Line, T.Col);
    end);
  FActions.Add('navigate.gotoLine', 'Go to Line…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.GoToLine();
    end);
  FActions.Add('file.save', 'Save', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FEditors.SaveAll();
    end);
  FActions.Add('editor.closeTab', 'Close Tab', procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.FEditors.ActiveIndex() >= 0) then
        Self.FEditors.CloseDoc(Self.FEditors.ActiveIndex());
    end);
  FActions.Add('editor.nextTab', 'Next Tab', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FEditors.NextTab();
    end);
  FActions.Add('editor.prevTab', 'Previous Tab', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FEditors.PreviousTab();
    end);
  FActions.Add('find.inPath', 'Find in Files…', procedure [Weak Self] ()
    begin
      if Self = nil then
        Exit;
      if Self.FWork.Collapsed <> scNone then
        Self.ToggleFind();
      Self.FFind.Start(Self.SelectionPattern());
    end);
  FActions.Add('find.inFile', 'Find…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FindInFile(False);
    end);
  FActions.Add('find.replaceInFile', 'Replace…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FindInFile(True);
    end);
  FActions.Add('find.next', 'Find Next', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FindAgain(True);
    end);
  FActions.Add('find.previous', 'Find Previous', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FindAgain(False);
    end);
  FActions.Add('toolwindow.focusEditor', 'Focus Editor', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FocusEditor();
    end);
  FActions.Add('toolwindow.project', 'Project Tool Window', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ToggleProject();
    end);
  FActions.Add('toolwindow.find', 'Find Tool Window', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ToggleFind();
    end);
  FActions.Add('toolwindow.hideAll', 'Hide All Tool Windows', procedure [Weak Self] ()
    begin
      if Self = nil then
        Exit;
      if (Self.FSide.Collapsed = scNone) or (Self.FWork.Collapsed = scNone) then
      begin
        Self.FSide.Collapsed := scFirst;
        Self.FWork.Collapsed := scSecond;
      end
      else
      begin
        Self.FSide.Collapsed := scNone;
        Self.FWork.Collapsed := scNone;
      end;
      Self.UpdateToolButtons();
    end);
  FActions.Add('build.buildProject', 'Build Project', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.RunBuild('compile', 'Build');
    end);
  FActions.Add('hexagram.runTests', 'Run All Tests', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.RunAllTests();
    end);
  FActions.Add('testing.rerunFailed', 'Rerun Failed Tests', procedure [Weak Self] ()
    begin
      if Self = nil then
        Exit;
      Self.ShowBottom(4);
      Self.FTests.RerunFailed();
    end);
  FActions.Add('toolwindow.tests', 'Tests Tool Window', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ToggleBottom(4);
    end);
  FActions.Add('hexagram.clean', 'Clean Project', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.RunBuild('clean', 'Clean');
    end);
  FActions.Add('toolwindow.build', 'Build Tool Window', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ToggleBottom(1);
    end);
  FActions.Add('toolwindow.run', 'Run Tool Window', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ToggleBottom(2);
    end);
  FActions.Add('run.run', 'Run', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.RunLast();
    end);
  FActions.Add('run.editConfigs', 'Edit Configurations…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.EditRunConfigs();
    end);
  FActions.Add('run.chooseConfig', 'Run…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ChooseRunConfig();
    end);
  FActions.Add('run.rerun', 'Rerun', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FRun.Rerun();
    end);
  FActions.Add('run.stop', 'Stop', procedure [Weak Self] ()
    begin
      if Self = nil then
        Exit;
      if Self.FDebug.Active() then
        Self.FDebug.Stop()
      else
        Self.FRun.Stop();
    end);
  FActions.Add('run.debug', 'Debug', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.DebugLast();
    end);
  FActions.Add('run.chooseDebugConfig', 'Debug…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ChooseDebugConfig();
    end);
  FActions.Add('toolwindow.debug', 'Debug Tool Window', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ToggleBottom(3);
    end);
  FActions.Add('debug.toggleBreakpoint', 'Toggle Breakpoint', procedure [Weak Self] ()
    var
      D: TEditorDoc;
    begin
      if Self = nil then
        Exit;
      D := Self.FEditors.Active();
      if D <> nil then
        Self.ToggleBreakpoint(D.Path, D.Editor.Caret.Line);
    end);
  FActions.Add('debug.resume', 'Resume Program', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FDebug.Resume();
    end);
  FActions.Add('debug.stepOver', 'Step Over', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FDebug.StepOver();
    end);
  FActions.Add('debug.stepInto', 'Step Into', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FDebug.StepIn();
    end);
  FActions.Add('debug.stepOut', 'Step Out', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FDebug.StepOut();
    end);
  FActions.Add('debug.runToCursor', 'Run to Cursor', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.RunToCursor();
    end);
  FActions.Add('debug.pause', 'Pause Program', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FDebug.Pause();
    end);
  FActions.Add('debug.editBreakpoint', 'Breakpoint Condition…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.EditBreakpointCondition();
    end);
  FActions.Add('debug.newWatch', 'New Watch…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.NewWatch();
    end);
  FActions.Add('debug.stopOnExceptions', 'Stop on Raised Exceptions', procedure [Weak Self] ()
    begin
      if Self = nil then
        Exit;
      Self.FDebug.CatchExceptions := not Self.FDebug.CatchExceptions;
      if Self.FCatchItem <> nil then
        Self.FCatchItem.Checked := Self.FDebug.CatchExceptions;
      Self.StoreSession();
    end);
  FActions.Add('debug.evaluate', 'Evaluate Expression…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowBottom(3);
    end);
  FActions.Add('navigate.selectIn', 'Select in Project View', procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.FEditors.Active() <> nil) then
      begin
        if Self.FSide.Collapsed <> scNone then
          Self.ToggleProject();
        Self.FTree.Reveal(Self.FEditors.Active().Path);
      end;
    end);
  FActions.Add('project.newFile', 'New…', procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ShowNewMenu(Self.NewTargetDir(True));
    end);
  FActions.Add('project.newInThisDirectory', 'New in This Directory…', procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ShowNewMenu(Self.NewTargetDir(False));
    end);
  FActions.Add('file.openFile', 'Open File…', procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ChooseFile();
    end);
  FActions.Add('file.openProject', 'Open Project…', procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ChooseProject();
    end);
  FActions.Add('file.settings', 'Settings…', procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ShowSettings();
    end);
  FActions.Add('file.exit', 'Exit', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.Close();
    end);
  FActions.Add('hexagram.about', 'About Hexagram', procedure [Weak Self] ()
    begin
      if Self <> nil then
        NewAboutDialog(HexagramVersion, Self).ShowIn(Self);
    end);
end;

function THexagramWindow.MenuAction(AMenu: TMenu; const AId: string): TMenuItem;
var
  A: TUiAction;
  Id: string;
begin
  A := FActions.Find(AId);
  Id := AId;
  Result := AMenu.Add(A.Text, procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FActions.Execute(Id);
    end);
  FMenuItems.Add(Result);
  FMenuActions.Add(AId);
end;

procedure THexagramWindow.BuildMenus(ABar: TMenuBar);
var
  M, Sub: TMenu;
  Ids: TList<string>;
  I: Int;
  It: TMenuItem;
  KeyId: string;
begin
  M := ABar.AddMenu('&File');
  MenuAction(M, 'project.newFile');
  MenuAction(M, 'project.newInThisDirectory');
  M.AddSeparator();
  MenuAction(M, 'file.openFile');
  MenuAction(M, 'file.openProject');
  M.AddSeparator();
  MenuAction(M, 'file.settings');
  M.AddSeparator();
  MenuAction(M, 'file.save');
  MenuAction(M, 'editor.closeTab');
  M.AddSeparator();
  MenuAction(M, 'file.exit');
  M := ABar.AddMenu('&Edit');
  MenuAction(M, 'find.inFile');
  MenuAction(M, 'find.replaceInFile');
  MenuAction(M, 'find.next');
  MenuAction(M, 'find.previous');
  M.AddSeparator();
  MenuAction(M, 'code.extendSelection');
  MenuAction(M, 'code.shrinkSelection');
  M.AddSeparator();
  MenuAction(M, 'find.inPath');
  MenuAction(M, 'find.usages');
  MenuAction(M, 'find.showUsages');
  M := ABar.AddMenu('&View');
  Sub := M.AddSubMenu('Tool Windows');
  MenuAction(Sub, 'toolwindow.project');
  MenuAction(Sub, 'toolwindow.structure');
  MenuAction(Sub, 'toolwindow.find');
  MenuAction(Sub, 'toolwindow.build');
  MenuAction(Sub, 'toolwindow.run');
  MenuAction(Sub, 'toolwindow.debug');
  MenuAction(Sub, 'toolwindow.tests');
  MenuAction(Sub, 'toolwindow.hideAll');
  Sub := M.AddSubMenu('Keymap');
  Ids := BundledKeymapIds();
  for I := 0 to Ids.Count - 1 do
  begin
    KeyId := Ids[I];
    It := Sub.Add(BundledKeymap(KeyId).Name, procedure [Weak Self] ()
      begin
        if Self <> nil then Self.UseKeymap(KeyId);
      end);
    It.Checkable := True;
    FKeymapItems.Add(It);
  end;
  M := ABar.AddMenu('&Navigate');
  MenuAction(M, 'navigate.searchEverywhere');
  MenuAction(M, 'navigate.gotoClass');
  MenuAction(M, 'navigate.gotoFile');
  MenuAction(M, 'navigate.gotoSymbol');
  MenuAction(M, 'navigate.superMethod');
  MenuAction(M, 'navigate.typeHierarchy');
  MenuAction(M, 'navigate.callHierarchy');
  MenuAction(M, 'navigate.fileStructure');
  MenuAction(M, 'navigate.declaration');
  MenuAction(M, 'navigate.implementation');
  MenuAction(M, 'navigate.findAction');
  MenuAction(M, 'navigate.recentFiles');
  MenuAction(M, 'navigate.recentLocations');
  MenuAction(M, 'navigate.navigationBar');
  M.AddSeparator();
  MenuAction(M, 'navigate.back');
  MenuAction(M, 'navigate.forward');
  MenuAction(M, 'navigate.gotoLine');
  MenuAction(M, 'navigate.selectIn');
  M := ABar.AddMenu('&Code');
  MenuAction(M, 'code.commentLine');
  MenuAction(M, 'code.commentBlock');
  M.AddSeparator();
  Sub := M.AddSubMenu('Folding');
  MenuAction(Sub, 'code.fold');
  MenuAction(Sub, 'code.unfold');
  MenuAction(Sub, 'code.foldAll');
  MenuAction(Sub, 'code.unfoldAll');
  M := ABar.AddMenu('&Build');
  MenuAction(M, 'build.buildProject');
  MenuAction(M, 'hexagram.runTests');
  MenuAction(M, 'testing.rerunFailed');
  MenuAction(M, 'hexagram.clean');
  M := ABar.AddMenu('&Run');
  MenuAction(M, 'run.run');
  MenuAction(M, 'run.chooseConfig');
  MenuAction(M, 'run.rerun');
  MenuAction(M, 'run.stop');
  M.AddSeparator();
  MenuAction(M, 'run.debug');
  MenuAction(M, 'run.chooseDebugConfig');
  MenuAction(M, 'run.editConfigs');
  MenuAction(M, 'debug.toggleBreakpoint');
  MenuAction(M, 'debug.resume');
  MenuAction(M, 'debug.stepOver');
  MenuAction(M, 'debug.stepInto');
  MenuAction(M, 'debug.stepOut');
  MenuAction(M, 'debug.runToCursor');
  MenuAction(M, 'debug.pause');
  M.AddSeparator();
  MenuAction(M, 'debug.editBreakpoint');
  MenuAction(M, 'debug.newWatch');
  FCatchItem := MenuAction(M, 'debug.stopOnExceptions');
  FCatchItem.Checkable := True;
  FCatchItem.Checked := True;
  M := ABar.AddMenu('&Help');
  MenuAction(M, 'hexagram.about');
end;

procedure THexagramWindow.RefreshShortcuts();
var
  I: Int;
  Ids: TList<string>;
begin
  for I := 0 to FMenuItems.Count - 1 do
    FMenuItems[I].SetShortcutText(BindingText(FKeymap, FMenuActions[I], IsMacStyle()));
  Ids := BundledKeymapIds();
  for I := 0 to FKeymapItems.Count - 1 do
    FKeymapItems[I].Checked := Ids[I] = FKeymapId;
  UpdateToolBar();
end;

procedure THexagramWindow.UseKeymap(const AId: string);
var
  K: TKeymap;
begin
  K := BundledKeymap(AId);
  if K = nil then
  begin
    K := BundledKeymap(BundledKeymapNameFor(IsMacStyle()));
    FKeymapId := BundledKeymapNameFor(IsMacStyle());
  end
  else
    FKeymapId := AId;
  FKeymap := K;
  FDispatcher.Keymap := K;
  FDispatcher.Reset();
  if FMenuItems.Count > 0 then
    RefreshShortcuts();
  if FStatus <> nil then
    UpdateStatus();
end;

procedure THexagramWindow.SetWatcher(AValue: IFileWatcher);
begin
  if FDiskWatch <> nil then
    FDiskWatch.Stop();
  FWatcher := AValue;
  FDiskWatch := nil;
  FRefresh := nil;
  if AValue <> nil then
  begin
    FDiskWatch := TDiskWatch.Create(AValue, Backend());
    FDiskWatch.Changed.Connect(procedure [Weak Self] (E: TFileEvent)
      begin
        if Self <> nil then
          Self.DiskChanged(E);
      end);
  end;
  FEditors.DiskWatch := FDiskWatch;
  StartRefresh();
end;

{ The modules' directories are watched once the index is built; what
  changes there reaches the index, the file list and the Project tree. }
procedure THexagramWindow.StartRefresh();
var
  I: Int;
  P: string;
  Pending: TList<TFileEvent>;
  E: TFileEvent;
begin
  if (FIndex = nil) or (FDiskWatch = nil) or (FRefresh <> nil) then
    Exit;
  FRefresh := TIndexRefresh.Create(FIndex, FFs,
    function (const AName: string): Boolean
    begin
      Result := IsSkippedDirectory(AName);
    end);
  for I := 0 to FProject.Modules.Count - 1 do
    for P in FRefresh.AddRoot(FProject.Modules[I].ProjectDir) do
      FDiskWatch.Watch(P);
  if FDiskPending <> nil then
  begin
    Pending := FDiskPending;
    FDiskPending := nil;
    for E in Pending do
      DiskChanged(E);
  end;
end;

procedure THexagramWindow.DiskChanged(const AEvent: TFileEvent);
var
  C: TRefreshChanges;
  P: string;
begin
  if FRefresh = nil then
  begin
    if FDiskPending = nil then
      FDiskPending := TList<TFileEvent>.Create();
    FDiskPending.Add(AEvent);
    Exit;
  end;
  C := FRefresh.Apply(AEvent,
    function (const APath: string): Boolean
    begin
      Result := Self.FEditors.DocOf(APath) <> nil;
    end);
  for P in C.Watch do
    FDiskWatch.Watch(P);
  for P in C.Unwatch do
    FDiskWatch.Unwatch(P);
  { A new list: background jobs hold the old one. }
  if (C.Added.Count > 0) or (C.Removed.Count > 0) then
    FFiles := CollectProjectFiles(FProject, FFs);
  for P in C.Directories do
    FTree.RefreshDir(P);
end;

procedure THexagramWindow.StoreSession();
var
  S: TSession;
  I, L: Int;
  D: TEditorDoc;
  P: string;
  State: TWindowState;
begin
  S := TSession.Create();
  S.Keymap := FKeymapId;
  S.RunConfig := FLastRun;
  S.Active := FEditors.ActiveIndex();
  for I := 0 to FEditors.DocCount() - 1 do
  begin
    D := FEditors.Doc(I);
    S.AddFile(D.Path, D.Editor.Caret.Line, D.Editor.Caret.Col);
  end;
  for P in FBreakpoints.Paths() do
    for L in FBreakpoints.Lines(P) do
      S.AddBreakpoint(P, L, FBreakpoints.Condition(P, L));
  for P in FDebug.WatchExpressions() do
    S.Watches.Add(P);
  S.CatchExceptions := FDebug.CatchExceptions;
  S.SideWidth := FSide.Position;
  S.BottomPage := BottomToolWindow();
  S.BottomHeight := FWork.SecondPaneSize;
  { The frame: as it is when normal, else as it was. }
  State := Self.PlatformWindow.State();
  if State = wsNormal then
  begin
    FNormalFrame := TRectF.FromPointSize(Self.PlatformWindow.Position(), Self.Size);
    FHasNormalFrame := True;
  end;
  if FHasNormalFrame then
  begin
    S.WindowX := FNormalFrame.Left;
    S.WindowY := FNormalFrame.Top;
    S.WindowWidth := FNormalFrame.Width;
    S.WindowHeight := FNormalFrame.Height;
    S.WindowMaximised := (State = wsMaximised) or (State = wsFullScreen);
  end;
  try
    SaveSession(FFs, FProject.ProjectDir, S);
  except
    on E: EFileError do
      ;
  end;
end;

function THexagramWindow.GetBottomHeight(): Float32;
begin
  Result := FWork.SecondPaneSize;
end;

procedure THexagramWindow.SetBottomHeight(AValue: Float32);
begin
  FWork.SecondPaneSize := AValue;
end;

function THexagramWindow.BottomToolWindow(): Int;
begin
  if FWork.Collapsed = scNone then
    Result := FBottom.Current
  else
    Result := -1;
end;

procedure THexagramWindow.RestoreSession();
var
  S: TSession;
  I: Int;
begin
  S := LoadSession(FFs, FProject.ProjectDir);
  if (S.Keymap <> '') and (S.Keymap <> FKeymapId) then
    UseKeymap(S.Keymap);
  FLastRun := S.RunConfig;
  { Where the window was, at its size; maximised once it shows. }
  if S.HasWindowFrame() then
  begin
    Self.PlatformWindow.SetSize(SizeF(S.WindowWidth, S.WindowHeight));
    Self.PlatformWindow.SetPosition(PointF(S.WindowX, S.WindowY));
    FNormalFrame := RectF(S.WindowX, S.WindowY, S.WindowWidth, S.WindowHeight);
    FHasNormalFrame := True;
    if S.WindowMaximised then
      Backend().InvokeLater(procedure [Weak Self] ()
        begin
          if Self <> nil then
            Self.PlatformWindow.SetState(wsMaximised);
        end);
  end;
  { The debugger's state first: the editors opened next show the
    breakpoints. }
  for I := 0 to S.Breakpoints.Count - 1 do
    if S.Breakpoints[I].Condition <> '' then
      FBreakpoints.SetCondition(S.Breakpoints[I].Path, S.Breakpoints[I].Line, S.Breakpoints[I].Condition)
    else if not FBreakpoints.Has(S.Breakpoints[I].Path, S.Breakpoints[I].Line) then
      FBreakpoints.Toggle(S.Breakpoints[I].Path, S.Breakpoints[I].Line);
  for I := 0 to S.Watches.Count - 1 do
    FDebug.AddWatch(S.Watches[I]);
  FDebug.CatchExceptions := S.CatchExceptions;
  if FCatchItem <> nil then
    FCatchItem.Checked := S.CatchExceptions;
  if S.SideWidth > 0 then
    FSide.Position := S.SideWidth;
  { Applied at the first layout, when the window's size is known. }
  if S.BottomHeight > 0 then
    FWork.SecondPaneSize := S.BottomHeight;
  if (S.BottomPage >= 0) and (S.BottomPage < FBottom.TabCount()) then
    ShowBottom(S.BottomPage);
  for I := 0 to S.Files.Count - 1 do
    if FFs.Exists(S.Files[I].Path) then
      FEditors.Open(S.Files[I].Path, S.Files[I].Line, S.Files[I].Col);
  if (S.Active >= 0) and (S.Active < FEditors.DocCount()) then
    FEditors.Tabs.Current := S.Active;
  for I := 0 to FEditors.DocCount() - 1 do
    RefreshDecorations(FEditors.Doc(I).Path);
  { Saved as they change, so a quit that skips closing keeps them. }
  FDebug.WatchesChanged.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then Self.StoreSession();
    end);
end;

end.
