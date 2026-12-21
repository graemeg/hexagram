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
  hx.ui.runpanel, hx.ui.debugpanel, hx.ui.testpanel, hx.ui.problemspanel, hx.core.lineops, hx.lang.edits, hx.lang.completion, hx.ui.completion, hx.ui.insight, bui.platform.events, hx.project.testrun, hx.ui.diskwatch, hx.ui.hierarchypanel,
  hx.lang.tree, hx.lang.parser, hx.lang.incremental, hx.lang.outline, hx.lang.queries, hx.lang.resolve, hx.lang.lexer, hx.lang.syntax, hx.lang.runmarkers, hx.ui.runconfigdialog,
  hx.core.settings, hx.ui.settingsdialog, bui.widgets.codeedit, bui.core.signals, hx.index.code, hx.index.store, hx.index.usages, hx.index.refresh, hx.core.fuzzy,
  hx.project.newfile, hx.ui.newelement, hx.index.rename, hx.ui.renamedialog, hx.lang.generate, hx.core.templates,
  hx.core.localhistory, hx.ui.historydialog, hx.vcs.status, hx.vcs.changes, hx.vcs.git, hx.ui.vcs, hx.ui.commit, bui.core.colour,
  hx.vcs.log, hx.vcs.blame, hx.ui.blame, hx.ui.gitlog, hx.ui.diffviewer, bui.widgets.diffview, hx.ui.push, hx.ui.branches;

const
  { The Git tool window's page among the bottom tool windows. }
  GitPage = 7;

type
  { Open a project in a window of its own (the composition root's job);
    False when it could not be opened. }
  TOpenProjectProc = reference to function(const AProjectFile: string): Boolean;
  { A build tool made as ASettings say (the composition root's job). }
  TNewBuildToolFunc = reference to function(ASettings: TIdeSettings): IBuildTool;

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

  TGitResultProc = reference to procedure(AResult: TObject);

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
    FProjectButton, FFindButton, FBuildButton, FRunButton, FDebugButton, FTestsButton, FProblemsButton: TToolButton;
    FGitButton: TToolButton;
    FCommitButton: TToolButton;
    FBottom: TTabControl;
    FBuild: TBuildPanel;
    FBuildTool: IBuildTool;
    FBuildJob: TBuildJob;
    FRun: TRunPanel;
    FLastRun: string;
    FDebug: TDebugPanel;
    FTests: TTestPanel;
    FHierarchy: THierarchyPanel;
    FProblemsPanel: TProblemsPanel;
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
    FNewBuildTool: TNewBuildToolFunc;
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
    { Git (docs/plan.adoc, "Git"): nil outside a working tree. }
    FVcs: TGitRepository;
    FVcsStatus: TVcsStatus;
    { HEAD's text of each open file HEAD has (absolute paths). }
    FVcsHeads: TDictionary<string, string>;
    FVcsJob: TThread;
    { Asked again while a refresh ran: run one more when it ends. }
    FVcsAgain: Boolean;
    FBranchButton: TToolButton;
    { Each open file's changes against HEAD, as its gutter marks them. }
    FVcsChanges: TDictionary<string, TList<TLineChange>>;
    FChangePopup: TChangePopup;
    { Annotate with Git Blame: each annotated file's blame (nil while git
      reads it); the popup over an annotation, and the annotation the
      pointer is over. }
    FBlames: TDictionary<string, TBlameResult>;
    FBlamePopup: TBlamePopup;
    FBlamePopupPath: string;
    FHoverPath: string;
    FHoverLine: Int;
    FBlameShowTimer, FBlameCheckTimer: TTimerId;
    FBlameShowPending, FBlameChecking: Boolean;
    { git blame, log and diff running on worker threads. }
    FGitJobs: TList<TThread>;
    { The Git tool window's log; HEAD when it was read; a commit to select
      once it is read. }
    FGitLog: TGitLogPanel;
    { The Commit tool window, beside Project and Structure; a commit is
      running. }
    FCommitPage: TVBox;
    FCommit: TCommitPanel;
    FCommitting: Boolean;
    { Commit Message History: the messages committed, the latest first,
      kept in the session while the setting is on. }
    FCommitMessages: TList<string>;
    { Commit and Push…: the Push dialog follows a commit that worked. }
    FPushAfterCommit: Boolean;
    { A fetch, pull or push is running. }
    FRemoteBusy: Boolean;
    FLogHead: string;
    FLogLoading: Boolean;
    FLogWanted: string;
    { The history shown is a file's, followed through renames. }
    FLogFollow: Boolean;
    procedure RunGit(AWork: TGitWork; ADone: TGitResultProc);
    procedure ToggleAnnotations();
    { What the commit selected in the Git log changed in ARelPath: its
      parent's text beside its own. }
    procedure ShowCommitDiff(const ARelPath: string);
    { HEAD's text of the file chosen in the Project tree (when it has the
      focus) or the active editor's, beside the editor's or the disk's. }
    procedure ShowDiff();
    { The path a Git command acts on: the Project tree's row when the tree
      has the focus, else the active editor's file; '' for none. }
    function ChosenPath(): string;
    { The diff viewer with the focus, or nil. }
    function FocusedDiff(): TDiffViewer;
    { A document's editor has the focus. }
    function DocEditorFocused(): Boolean;
    procedure Annotate(const APath: string);
    procedure AnnotationsDone(const APath: string; AResult: TBlameResult);
    procedure ApplyAnnotations(const APath: string);
    procedure Reannotate();
    function BlameCommitAt(const APath: string; ALine: Int): TBlameCommit;
    procedure AnnotationHovered(const APath: string; ALine: Int);
    procedure ShowBlamePopup(const APath: string; ALine: Int);
    procedure CheckBlamePopup();
    procedure LoadLog();
    procedure LogLoaded(AResult: TLogResult);
    procedure LoadCommitFiles(C: TCommit);
    procedure ToggleGitLog();
    procedure ToggleCommit();
    { The Commit tool window, its message focused (Commit…). }
    procedure ShowCommit();
    procedure DoCommit();
    function PartialTexts(APaths: TList<string>): TDictionary<string, string>;
    procedure DoFetch();
    procedure DoPull();
    procedure DoPush(AForce: Boolean);
    { A fetch, pull or push finished: ATitle names it in a dialog of git's
      words when it failed. }
    procedure RemoteDone(AResult: TGitOutcome; const ATitle: string);
    procedure ShowGitError(const ATitle, AMessage: string);
    function BranchAction(const AName: string; ARemote: Boolean): TProc;
    function NewBranchAction(const AFrom: string): TProc;
    function RenameBranchAction(const AName: string): TProc;
    function DeleteBranchAction(const AName: string): TProc;
    { Checkout, or a new branch: the editors saved first, git on a worker
      thread, the editors showing what it wrote. }
    procedure SwitchBranch(AWork: TGitWork);
    procedure CheckoutBranchNamed(const AName: string; ARemote: Boolean);
    procedure AskNewBranch(const AFrom: string);
    procedure StartNewBranch(const AName, AFrom: string; ACheckout: Boolean);
    procedure AskRenameBranch(const AName: string);
    procedure RenameBranch(const AOld, ANew: string);
    procedure DeleteBranch(const AName: string; AForce: Boolean);
    procedure CommitDone(AResult: TCommitResult);
    { The Commit tool window offers the messages kept, or (the setting
      off) none, forgetting them; True when some were forgotten. }
    function ApplyCommitHistory(): Boolean;
    procedure AskRollback();
    procedure DoRollback(APaths: TList<string>);
    { HEAD's text of repository-relative ARelPath (its original's, when
      renamed; none for a new file) beside the editor's or the disk's
      (none for a deleted file). }
    procedure ShowChangeDiff(const ARelPath: string);
    { A box in the Commit tool window's diff of ARelPath was toggled:
      AKeys are its changes (HunkKeys), in the view's order. }
    procedure ChangeTexts(const ARelPath: string; out AHead, ACurrent: string);
    procedure ShowChangeBoxes(V: TDiffViewer; const ARelPath, AHead, ACurrent: string);
    procedure RefreshChangeDiffs();
    procedure RetickChangeDiffs();
    procedure ChangeBoxToggled(const ARelPath: string; AKeys: TList<string>; AView: TDiffView; AIndex: Int);
    procedure ShowChangePopup(const APath: string; AIndex: Int);
    procedure CloseChangePopup();
    procedure ChangeCommand(const APath: string; ACommand: TChangeCommand);
    procedure GoToChange(ANext: Boolean);
    procedure RollbackChange(const APath: string; AIndex: Int);
    procedure RollbackLines();
    function ChangesOf(const APath: string): TList<TLineChange>;
    procedure VcsDone(ASnapshot: TVcsSnapshot);
    procedure ApplyVcs();
    procedure UpdateChangeMarks(const APath: string);
    function VcsColorOf(const APath: string): TColor;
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
    { Refactor > Rename. }
    FRenameDialog: TRenameDialog;
    { File > Local History. }
    FLocalHistory: TLocalHistory;
    FHistoryDialog: TLocalHistoryDialog;
    FClock: TClockFunc;
    procedure RecordRevision(const APath, ACaption: string);
    procedure ShowLocalHistory(const APath: string; ARevisionId: Int = -1);
    procedure ShowRecentChanges();
    procedure RevertTo(const APath, AText: string);
    function FileTextOf(const APath: string; out AText: string): Boolean;
    function OutsideProject(const APath: string): Boolean;
    procedure RenameAtCaret();
    procedure DoRename(const APath: string; AOffset: Int; const ANewName: string; APreview: Boolean);
    procedure ApplyRename(const APlan: TRenamePlan);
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
    { Inlay hints: the parameter names before the literal arguments of the
      active editor's lines in view, and some either side, a moment after
      it is shown, scrolled or edited. }
    FHintsTimer: TTimerId;
    FHintsPending: Boolean;
    procedure ScheduleParameterHints();
    procedure UpdateParameterHints();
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
    { Multiple carets: a caret at the end of each line of the selection;
      one more on the line above the top caret, or below the bottom one. }
    procedure AddCaretsToLineEnds();
    procedure CloneCaret(ADelta: Int);
    procedure NarrowSelection();
    procedure CommentLines();
    procedure CommentBlock();
    { Duplicate, Delete and Move Line, Move Statement: the edit applied
      as one undo step, the selection as it says. }
    procedure ApplyLineEdit(ADoc: TEditorDoc; const AEdit: TLineEdit);
    procedure EditLines(AKind: Int);
    procedure MoveStatement(AUp: Boolean);
    procedure GoToProblem(ANext: Boolean);
    procedure GoToLastEdit();
    procedure ShowExecutionPoint();
    { Alt+Enter: what can be done at the caret (hx.lang.edits). }
    procedure ShowIntentions();
    procedure AddUnitToUsesAtCaret(const AUnit: string);
    { Generate (Alt+Insert), Override Methods (Ctrl+O), Implement Methods
      (Ctrl+I) and Class Completion (Ctrl+Shift+C), hx.lang.generate. }
    FOverrides: TList<TMethodSig>;
    function PascalEditorFocused(): Boolean;
    procedure ApplySourceEdits(ADoc: TEditorDoc; AEdits: TList<TSourceEdit>);
    procedure ShowGenerateMenu();
    procedure GenerateMember(ADestructor: Boolean);
    procedure ShowOverrideMethods();
    procedure OverrideChosen(AIndex: Int);
    procedure ImplementMethodsAtCaret();
    procedure ClassCompletionAtCaret();
    { Live templates (hx.core.templates): the stops of the one inserted
      last, in FTplPath, while Tab moves through them. }
    FTplPath: string;
    FTplStops: TList<TTemplateStop>;
    FTplIndex: Int;
    FTplLength: Int;
    function TemplateKey(const E: TKeyEvent): Boolean;
    function ExpandAbbreviationAtCaret(): Boolean;
    procedure ApplyExpansion(ADoc: TEditorDoc; AStart, AEnd: Int; const AExpansion: TExpansion);
    procedure NextTemplateStop();
    procedure ShowLiveTemplates(ASurround: Boolean);
    procedure InsertLiveTemplate(const AAbbreviation: string);
    procedure SurroundWith(const AAbbreviation: string);
    { Completion: the popup while open, what it completes, and the text
      the last edit inserted when it was one character. }
    FCompletion: TCompletionPopup;
    FComp: TCompletion;
    FCompPath: string;
    FCompInserting: Boolean;
    FLastInsert: string;
    { ASmart: Smart completion (Ctrl+Shift+Space), only what fits the type
      expected at the caret. }
    procedure StartCompletion(AExplicit: Boolean; ASmart: Boolean = False);
    procedure UpdateCompletion();
    procedure CloseCompletion();
    procedure InsertCompletion(AIndex: Int; AReplace: Boolean);
    function CompletionKey(const E: TKeyEvent): Boolean;
    procedure CompletionTyped(ADoc: TEditorDoc);
    { Parameter Info (Ctrl+P, and as a call's parentheses open) and Quick
      Documentation (F1, Ctrl+Q in IntelliJ IDEA's keymap). }
    FParamInfo: TParameterInfoPopup;
    FQuickDoc: TQuickDocPopup;
    FQuickDef: TQuickDefinitionPopup;
    procedure ShowParameterInfo(AExplicit: Boolean);
    procedure UpdateParameterInfo();
    procedure CloseParameterInfo();
    procedure ShowQuickDocumentation();
    procedure CloseQuickDocumentation();
    { Quick Definition (Ctrl+Shift+I): the definition's source in a popup. }
    procedure ShowQuickDefinition();
    procedure CloseQuickDefinition();
    function UnitFinder(): TUnitSourceFunc;
    function AnchorAt(ADoc: TEditorDoc; AOffset: Int): TRectF;
    { ADoc's problems, the compiler's and the parser's, in text order. }
    function FileProblems(ADoc: TEditorDoc): TList<TDiagnostic>;
    procedure RefreshProblemsPanel();
    procedure UpdateFolds(ADoc: TEditorDoc);
    procedure FoldAtCaret(AFold: Boolean);
    procedure FoldEverything(AFold: Boolean);
    procedure GoToCounterpart();
    procedure GoToDeclaration();
    { A used unit's source, by unit name: an open editor's text, else the file. }
    function UnitSource(const AFromPath, AUnitName: string; out APath, AText: string): Boolean;
    procedure CheckFile(const APath: string);
    procedure ShowProblems(const APath: string; AProblems: TList<TDiagnostic>);
    procedure ApplyProblems(ADoc: TEditorDoc);
    procedure ToggleBreakpoint(const APath: string; ALine: Int);
    procedure RefreshDecorations(const APath: string);
    function RunMarkersOf(ADoc: TEditorDoc; ALines: TList<Int>): TList<TRunMarker>;
    function HasRunGlyph(const APath: string; ALine: Int): Boolean;
    procedure OfferRun(const APath: string; ALine: Int);
    procedure RunTestsMatching(const AModule, AFilter: string);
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
    { Settings > Keymap: the user's changes to each keymap, by id. }
    FKeymapChanges: TDictionary<string, string>;
    function KeymapOverrides(const AId: string): string;
    function KeymapOverridesPath(const AId: string): string;
    procedure SaveKeymapOverrides(const AId, AText: string);
    procedure UpdateStatus();
    procedure UpdateToolButtons();
    function CurrentLocation(out ALocation: TLocation): Boolean;
    procedure Jump(const APath: string; ALine, ACol: Int);
    function FileItems(const APattern: string): TChooserItems;
    function StructureItems(const APattern: string): TChooserItems;
    procedure JumpToOffset(AOffset: Int);
    function ActionItems(const APattern: string): TChooserItems;
    { The chooser; its filter starts as the selection (one line) unless
      not AFromSelection. }
    procedure ShowChooser(const ATitle, APlaceholder: string; AProvider: TChooserProvider;
      AFromSelection: Boolean = True);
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
    { Makes the build tool again when the settings are applied, so a
      PasBuild chosen there builds from then on; nil keeps the one given. }
    property NewBuildTool: TNewBuildToolFunc read FNewBuildTool write FNewBuildTool;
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
    { Find the Git working tree holding the project, with ARunner running
      AGit, and show its state; nothing when there is none. }
    procedure StartVcs(ARunner: IProcessRunner; const AGit: string);
    { Read git's state again (after a save, on returning to the window). }
    procedure RefreshVcs();
    { A refresh is running or waiting to. }
    function VcsBusy(): Boolean;
    { The project is in a Git working tree. }
    function VcsActive(): Boolean;
    { The open change mark popup, or nil. }
    function ChangePopup(): TChangePopup;
    { The open popup over an annotation, or nil. }
    function BlamePopup(): TBlamePopup;
    procedure CloseBlamePopup();
    { APath's editor shows its annotations (or is having them read). }
    function Annotated(const APath: string): Boolean;
    { The Git tool window with the commit whose hash begins AHash selected
      (the log read first when it has not been). }
    procedure ShowCommitInLog(const AHash: string);
    { Show History: the Git tool window with the log of APath only (a file
      or a folder in the working tree). }
    procedure ShowHistory(const APath: string);
    { Push… (Ctrl+Shift+K): the Push dialog; nil without a repository. }
    function ShowPush(): TPushDialog;
    { The branches popup (the toolbar's branch, Branches…): nil without a
      repository. }
    function ShowBranches(): TMenuPopup;
    property GitLog: TGitLogPanel read FGitLog;
    property CommitPanel: TCommitPanel read FCommit;
    function CommitVisible(): Boolean;
    property FindPanel: TFindPanel read FFind;
    property Hierarchy: THierarchyPanel read FHierarchy;
    property ProblemsPanel: TProblemsPanel read FProblemsPanel;
    { The popups at the caret while they are open, else nil. }
    function ParameterInfo(): TParameterInfoPopup;
    function QuickDocumentation(): TQuickDocPopup;
    { The Quick Definition popup while it is open, else nil. }
    function QuickDefinition(): TQuickDefinitionPopup;
    { The Rename dialog while it is open, else nil. }
    function RenameDialog(): TRenameDialog;
    { The Local History dialog while it is open, else nil. }
    function HistoryDialog(): TLocalHistoryDialog;
    property LocalHistory: TLocalHistory read FLocalHistory;
    { Now, in milliseconds since the Unix epoch (for Local History). }
    property Clock: TClockFunc read FClock write FClock;
    property History: TNavigationHistory read FHistory;
    property KeymapId: string read FKeymapId;
    { The keymap in use, with the user's changes. }
    property Keymap: TKeymap read FKeymap;
  end;

implementation

uses
  StrUtils, SysUtils,
  bui.toolkit.types, bui.toolkit.theme, bui.toolkit.theme.highcontrast,
  DateUtils,
  hx.core.paths, hx.core.keys, hx.core.text, hx.core.comments, hx.ui.icons, hx.ui.keyboard, hx.core.diff,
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
  { Weak: a check holding the job would keep it running after the window
    let it go; a job being destroyed reads as nil, and stops. }
  X := BuildIndex(FPaths, FFs, FProjectDir, FCacheDir,
    function [Weak Self] (): Boolean
    begin
      Result := (Self = nil) or Self.Terminated;
    end);
  { Stopped (the window is closing): a partial index is not installed. }
  if Terminated then
    Exit;
  Done := FDone;
  FPlatform.InvokeLater(procedure [Weak Self] () begin Done(X); end);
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
  Preview: TKeyPreview;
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
  FLocalHistory := TLocalHistory.Create(AFs, JoinPath(AProject.ProjectDir, '.ide/history'));
  FKeymapChanges := TDictionary<string, string>.Create();
  FClock := function [Weak Self] (): Int64
    begin
      Result := NowMs();
    end;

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
  FCommitButton := TToolButton.Create(Stripe, 'Commit');
  FCommitButton.Icon := Icon('commit');
  FCommitButton.IconOnly := True;
  FCommitButton.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ToggleCommit(); end);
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
  FProblemsButton := TToolButton.Create(Stripe, 'Problems');
  FProblemsButton.Icon := Icon('problems');
  FProblemsButton.IconOnly := True;
  FProblemsButton.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ToggleBottom(6); end);
  FGitButton := TToolButton.Create(Stripe, 'Git');
  FGitButton.Icon := Icon('vcs');
  FGitButton.IconOnly := True;
  FGitButton.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ToggleGitLog(); end);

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
  FTree.StatusColor := function [Weak Self] (const APath: string): TColor
    begin
      if Self = nil then
        Result := TColor.FromHex('#00000000')
      else
        Result := Self.VcsColorOf(APath);
    end;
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

  FCommitPage := TVBox.Create(Left);
  FCommitPage.Layout.Stretch := 1;
  FCommitPage.Visible := False;
  Head := TLabel.Create(FCommitPage, 'Commit');
  Head.TextStyle := tsBodyStrong;
  Head.Layout.HAlign := alStart;
  FCommit := TCommitPanel.Create(FCommitPage);
  FCommit.Layout.Stretch := 1;
  FCommit.ShowNote('The project is not in a Git working tree');
  FCommit.AmendMessage := function [Weak Self] (): string
    begin
      if (Self = nil) or (Self.FVcs = nil) then
        Result := ''
      else
        Result := Self.FVcs.HeadMessage();
    end;
  FCommit.CommitRequested.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then Self.DoCommit();
    end);
  FCommit.RollbackRequested.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then Self.AskRollback();
    end);
  FCommit.RefreshRequested.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then Self.RefreshVcs();
    end);
  FCommit.DiffRequested.Connect(procedure [Weak Self] (ARelPath: string)
    begin
      if Self <> nil then Self.ShowChangeDiff(ARelPath);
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
  FProblemsPanel := TProblemsPanel.Create(nil);
  FBottom.AddTab('Problems', FProblemsPanel);
  FGitLog := TGitLogPanel.Create(nil);
  FBottom.AddTab('Git', FGitLog);
  FGitLog.RefreshRequested.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then Self.LoadLog();
    end);
  FGitLog.PathCleared.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowHistory('');
    end);
  FGitLog.CommitSelected.Connect(procedure [Weak Self] (C: TCommit)
    begin
      if (Self <> nil) and (C <> nil) then Self.LoadCommitFiles(C);
    end);
  FGitLog.FileActivated.Connect(procedure [Weak Self] (ARelPath: string)
    begin
      if Self <> nil then
        Self.ShowCommitDiff(ARelPath);
    end);
  FProblemsPanel.ProblemActivated.Connect(procedure [Weak Self] (AProblem: TDiagnostic)
    begin
      if Self <> nil then
        Self.Jump(AProblem.Path, AProblem.Line, AProblem.Col);
    end);
  FTests.BuildFailed.Connect(procedure [Weak Self] (AResult: TProcessResult)
    begin
      if Self <> nil then Self.ShowBuildFailure(AResult);
    end);
  FTests.RunAllRequested.Connect(procedure [Weak Self] (AUnused: Boolean)
    begin
      if Self <> nil then Self.RunAllTests();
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
  FEditors.Scrolled.Connect(procedure [Weak Self] (APath: string)
    begin
      if (Self <> nil) and (Self.FEditors.Active() <> nil) and (Self.FEditors.Active().Path = APath) then
        Self.ScheduleParameterHints();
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
      if Self = nil then
        Exit;
      if Self.FEditors.Active() <> nil then
        Self.RefreshDecorations(Self.FEditors.Active().Path);
      Self.RefreshProblemsPanel();
      Self.ScheduleParameterHints();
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
      if Self = nil then
        Exit;
      Self.ScheduleSyntaxCheck(APath);
      Self.UpdateChangeMarks(APath);
    end);
  FEditors.Saved.Connect(procedure [Weak Self] (APath: string)
    begin
      if Self = nil then
        Exit;
      Self.RecordRevision(APath, 'Saved');
      Self.CheckFile(APath);
      Self.RefreshVcs();
    end);
  { Local History: the text as opened, saved and changed outside the IDE,
    and unsaved changes a reload is about to replace. }
  FEditors.Opened.Connect(procedure [Weak Self] (APath: string)
    begin
      if Self = nil then
        Exit;
      Self.RecordRevision(APath, 'Opened');
      { Its colour on the tab now; its HEAD text when git answers. }
      Self.ApplyVcs();
      Self.RefreshVcs();
    end);
  { Back in the window: a commit or checkout in a terminal shows. }
  ActiveChanged.Connect(procedure [Weak Self] (AActive: Boolean)
    begin
      if (Self <> nil) and AActive then
        Self.RefreshVcs();
    end);
  FEditors.Reloading.Connect(procedure [Weak Self] (APath: string)
    var
      D: TEditorDoc;
    begin
      if Self = nil then
        Exit;
      D := Self.FEditors.DocOf(APath);
      if (D <> nil) and D.Modified then
        Self.RecordRevision(APath, 'Unsaved changes, before reload');
    end);
  FEditors.Reloaded.Connect(procedure [Weak Self] (APath: string)
    begin
      if Self <> nil then
        Self.RecordRevision(APath, 'External change');
    end);
  FEditors.OnAnnotationClicked := procedure [Weak Self] (const APath: string; ALine: Int)
    var
      C: TBlameCommit;
    begin
      if Self = nil then
        Exit;
      C := Self.BlameCommitAt(APath, ALine);
      if C <> nil then
      begin
        Self.CloseBlamePopup();
        Self.ShowCommitInLog(C.Hash);
      end;
    end;
  FEditors.OnAnnotationHovered := procedure [Weak Self] (const APath: string; ALine: Int)
    begin
      if Self <> nil then
        Self.AnnotationHovered(APath, ALine);
    end;
  FEditors.OnChangeMark := procedure [Weak Self] (const APath: string; AIndex: Int)
    begin
      if Self <> nil then
        Self.ShowChangePopup(APath, AIndex);
    end;
  FEditors.OnGutter := procedure [Weak Self] (const APath: string; ALine: Int)
    begin
      if Self = nil then
        Exit;
      if Self.HasRunGlyph(APath, ALine) then
        Self.OfferRun(APath, ALine)
      else
        Self.ToggleBreakpoint(APath, ALine);
    end;

  RegisterActions();
  FDispatcher := TKeyDispatcher.Create(nil);
  UseKeymap(AKeymapId);
  BuildMenus(Bar);
  RefreshShortcuts();
  InstallKeymap(Self, FDispatcher, FActions);
  { The completion list takes its keys before the keymap. }
  Preview := KeyPreview;
  KeyPreview := function [Weak Self] (const E: TKeyEvent): Boolean
    begin
      { Tab after a template's abbreviation, and through its stops. }
      if (Self <> nil) and (E.Phase = kpDown) and Self.TemplateKey(E) then
        Exit(True);
      if (Self <> nil) and (E.Phase = kpDown) and Self.CompletionKey(E) then
        Exit(True);
      if (Self <> nil) and (E.Phase = kpDown) and (E.Key = kcEscape) and (Self.ChangePopup() <> nil) then
      begin
        Self.CloseChangePopup();
        Exit(True);
      end;
      if (Self <> nil) and (E.Phase = kpDown) and (E.Key = kcEscape) and (Self.BlamePopup() <> nil) then
      begin
        Self.CloseBlamePopup();
        Exit(True);
      end;
      if (Self <> nil) and (E.Phase = kpDown) and (E.Key = kcEscape) and
        ((Self.ParameterInfo() <> nil) or (Self.QuickDocumentation() <> nil) or
        (Self.QuickDefinition() <> nil)) then
      begin
        Self.CloseQuickDocumentation();
        Self.CloseQuickDefinition();
        Self.CloseParameterInfo();
        Exit(True);
      end;
      { Escape in an editor with several carets leaves one, before it
        would leave the editor. }
      if (Self <> nil) and (E.Phase = kpDown) and (E.Key = kcEscape) and (ShortcutModifiers(E.Modifiers) = []) and
        (Self.FEditors.Active() <> nil) and Self.FEditors.Active().Editor.HasFocus() and
        (Self.FEditors.Active().Editor.CaretCount() > 1) then
      begin
        Self.FEditors.Active().Editor.KeepOneCaret();
        Exit(True);
      end;
      Result := Preview(E);
    end;
  SetRoot(Root);
  { Closing the window, by Exit, its shortcut or the close button, saves
    the modified editors first, as IntelliJ IDEA does on exit: the files
    are saved as they stand, with no question to answer (PasBuild#49). }
  Closed.Connect(procedure [Weak Self] ()
    begin
      if Self = nil then
        Exit;
      Self.FEditors.SaveAll();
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
  for I := 0 to FEditors.TabCount() - 1 do
    if FEditors.Doc(I) <> nil then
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
  FLastInsert := '';
  D := FEditors.DocOf(APath);
  if not AChange.Reset and (D <> nil) and (AChange.Start = AChange.OldEnd) and
    (AChange.NewEnd.Line = AChange.Start.Line) and (AChange.NewEnd.Col = AChange.Start.Col + 1) then
    FLastInsert := Copy(D.Editor.Line(AChange.Start.Line), AChange.Start.Col, 1);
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
    CompletionTyped(D);
    CloseQuickDocumentation();
    CloseQuickDefinition();
    if FLastInsert = '(' then
      ShowParameterInfo(False)
    else
      UpdateParameterInfo();
  end
  else
  begin
    if not FCompInserting then
    begin
      CloseCompletion();
      CloseQuickDocumentation();
      CloseQuickDefinition();
      UpdateParameterInfo();
    end;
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
        Self.UpdateParameterHints();
      end;
    end);
end;

procedure THexagramWindow.ScheduleParameterHints();
begin
  if FHintsPending then
    Backend().StopTimer(FHintsTimer);
  FHintsPending := True;
  FHintsTimer := Backend().StartTimer(150, procedure [Weak Self] ()
    begin
      if Self <> nil then
      begin
        Self.FHintsPending := False;
        Self.UpdateParameterHints();
      end;
    end);
end;

procedure THexagramWindow.UpdateParameterHints();
const
  { Lines either side of the view, so a short scroll finds them there. }
  Margin = 100;
var
  D: TEditorDoc;
  Text: string;
  First, Last, From, To_, I, J, At, Line, Col: Int;
  Hints: TList<TParameterHint>;
  H: TParameterHint;
  Inlays: TCodeInlays;
begin
  D := FEditors.Active();
  if D = nil then
    Exit;
  if not FSettings.ParameterHints or not IsPascalPath(D.Path) then
  begin
    if D.Editor.InlayCount() > 0 then
      D.Editor.ClearInlays();
    Exit;
  end;
  Text := D.Editor.Text;
  First := D.Editor.LineOfRow(Trunc(D.Editor.ScrollOffset.Y / D.Editor.LineHeight())) - Margin;
  if First < 0 then
    First := 0;
  Last := D.Editor.LineOfRow(Trunc((D.Editor.ScrollOffset.Y + D.Editor.Bounds.Height) / D.Editor.LineHeight())) +
    Margin;
  From := OffsetOfPos(D.Editor, CodePos(First, 0));
  if Last + 1 < D.Editor.LineCount() then
    To_ := OffsetOfPos(D.Editor, CodePos(Last + 1, 0))
  else
    To_ := Length(Text);
  Hints := ParameterHintsIn(D.Path, Text, TreeOf(D), From, To_, UnitFinder());
  { In order of offset (an inner call's come before the rest of its outer
    call's), then each line and column in one pass from First. }
  for I := 1 to Hints.Count - 1 do
  begin
    H := Hints[I];
    J := I - 1;
    while (J >= 0) and (Hints[J].Offset > H.Offset) do
    begin
      Hints[J + 1] := Hints[J];
      J := J - 1;
    end;
    Hints[J + 1] := H;
  end;
  SetLength(Inlays, 0);
  At := From;
  Line := First;
  Col := 0;
  for H in Hints do
  begin
    if (H.Offset < From) or (H.Offset >= To_) then
      Continue;
    while At < H.Offset do
    begin
      if Text[At] = 10 then
      begin
        Line := Line + 1;
        Col := 0;
      end
      else
        Col := Col + 1;
      At := At + 1;
    end;
    SetLength(Inlays, Length(Inlays) + 1);
    Inlays[Length(Inlays) - 1] := CodeInlay(Line, Col, H.Name + ':');
  end;
  D.Editor.SetInlays(Inlays);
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
    function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Self.UnitSource(AFrom, AUnit, APath, AText);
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
  RefreshDecorations(APath);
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

procedure THexagramWindow.ApplyLineEdit(ADoc: TEditorDoc; const AEdit: TLineEdit);
var
  E: TCodeEditor;
  Text: string;
  I: Int;
begin
  if not AEdit.Changed then
    Exit;
  E := ADoc.Editor;
  Text := '';
  for I := 0 to AEdit.Lines.Count - 1 do
  begin
    if I > 0 then
      Text := Text + #10;
    Text := Text + AEdit.Lines[I];
  end;
  E.SetSelection(CodePos(AEdit.First, 0), CodePos(AEdit.Last, Length(E.Line(AEdit.Last))));
  E.ReplaceSelection(Text);
  E.SetSelection(CodePos(AEdit.Anchor.Line, AEdit.Anchor.Col), CodePos(AEdit.Caret.Line, AEdit.Caret.Col));
end;

{ AKind: 0 duplicate, 1 delete, 2 move up, 3 move down. }
procedure THexagramWindow.EditLines(AKind: Int);
var
  D: TEditorDoc;
  A, C: TLinePos;
begin
  D := FEditors.Active();
  if (D = nil) or D.ReadOnly then
    Exit;
  A.Line := D.Editor.Anchor.Line;
  A.Col := D.Editor.Anchor.Col;
  C.Line := D.Editor.Caret.Line;
  C.Col := D.Editor.Caret.Col;
  case AKind of
    0: ApplyLineEdit(D, DuplicateLines(D.Editor.Text, A, C));
    1: ApplyLineEdit(D, DeleteLines(D.Editor.Text, A, C));
    2: ApplyLineEdit(D, MoveLines(D.Editor.Text, A, C, True));
    3: ApplyLineEdit(D, MoveLines(D.Editor.Text, A, C, False));
  end;
end;

{ Code > Move Statement: the caret's statement or declaration past its
  neighbour in the same list (hx.lang.queries StatementSwap). }
procedure THexagramWindow.MoveStatement(AUp: Boolean);
var
  D: TEditorDoc;
  A, C: TLinePos;
  F1, L1, F2, L2: Int;
begin
  D := FEditors.Active();
  if (D = nil) or D.ReadOnly or not IsPascalPath(D.Path) then
    Exit;
  if not StatementSwap(TreeOf(D), D.Editor.Text, OffsetOfPos(D.Editor, D.Editor.Caret), AUp, F1, L1, F2, L2) then
    Exit;
  A.Line := D.Editor.Anchor.Line;
  A.Col := D.Editor.Anchor.Col;
  C.Line := D.Editor.Caret.Line;
  C.Col := D.Editor.Caret.Col;
  ApplyLineEdit(D, SwapBlocks(D.Editor.Text, F1, L1, F2, L2, A, C));
end;

{ F2 / Shift+F2: the next (previous) problem in the file, round to the
  first (last); the status bar shows its message. }
procedure THexagramWindow.GoToProblem(ANext: Boolean);
var
  D: TEditorDoc;
  E: TCodeEditor;
  I, Best: Int;
  P, B: TCodeProblem;
  Found: Boolean;

  function After(const X, Y: TCodeProblem): Boolean;
  begin
    Result := (X.Line > Y.Line) or ((X.Line = Y.Line) and (X.Col > Y.Col));
  end;

  function AfterCaret(const X: TCodeProblem): Boolean;
  begin
    Result := (X.Line > E.Caret.Line) or ((X.Line = E.Caret.Line) and (X.Col > E.Caret.Col));
  end;

  function BeforeCaret(const X: TCodeProblem): Boolean;
  begin
    Result := (X.Line < E.Caret.Line) or ((X.Line = E.Caret.Line) and (X.Col < E.Caret.Col));
  end;

begin
  D := FEditors.Active();
  if (D = nil) or (D.Editor.ProblemCount() = 0) then
    Exit;
  E := D.Editor;
  Best := -1;
  for I := 0 to E.ProblemCount() - 1 do
  begin
    P := E.Problem(I);
    if ANext then
      Found := AfterCaret(P) and ((Best < 0) or After(B, P))
    else
      Found := BeforeCaret(P) and ((Best < 0) or After(P, B));
    if Found then
    begin
      Best := I;
      B := P;
    end;
  end;
  if Best < 0 then
    { Round to the first (last) in the file. }
    for I := 0 to E.ProblemCount() - 1 do
    begin
      P := E.Problem(I);
      if (Best < 0) or (ANext and After(B, P)) or (not ANext and After(P, B)) then
      begin
        Best := I;
        B := P;
      end;
    end;
  Jump(D.Path, B.Line, B.Col);
  UpdateStatus();
end;

{ Navigate > Last Edit Location: back to the place edited before the one
  at the caret (hx.core.history EditBefore). }
procedure THexagramWindow.GoToLastEdit();
var
  L: TLocation;
  T: TRecentLocation;
begin
  if not CurrentLocation(L) then
    L := Location('', -1, 0);
  if FRecent.EditBefore(L, T) then
    Jump(T.Path, T.Line, T.Col);
end;

{ Run > Show Execution Point (Alt+F10): back to where the program is
  paused. }
procedure THexagramWindow.ShowExecutionPoint();
begin
  if (FExecPath <> '') and (FExecLine >= 0) then
    Jump(FExecPath, FExecLine, 0);
end;

{ Alt+Enter: for a name the file cannot see, declared at the top level of
  a unit the index knows, Add the unit to the uses clause (one item for
  each such unit). }
procedure THexagramWindow.ShowIntentions();
var
  D: TEditorDoc;
  Text, Name, U: string;
  At, S, E: Int;
  Sym: TCodeSymbol;
  Units, Used: TList<string>;
  Items: TChooserItems;
  It: TChooserItem;
  T: TDeclTarget;
  Visible: Boolean;
begin
  D := FEditors.Active();
  if (D = nil) or not IsPascalPath(D.Path) then
    Exit;
  Items := TChooserItems.Create();
  Text := D.Editor.Text;
  At := OffsetOfPos(D.Editor, D.Editor.Caret);
  S := At;
  while (S > 0) and IsWordByte(Text[S - 1]) do
    S := S - 1;
  E := At;
  while (E < Length(Text)) and IsWordByte(Text[E]) do
    E := E + 1;
  if not D.ReadOnly and (FIndex <> nil) and (E > S) and not ((S > 0) and (Text[S - 1] = Ord('.'))) and
    not ((Text[S] >= Ord('0')) and (Text[S] <= Ord('9'))) then
  begin
    Name := Copy(Text, S, E - S);
    T := FindDeclaration(D.Path, Text, At,
      function (const AFrom, AUnit: string; out APath, AText: string): Boolean
      begin
        Result := Self.UnitSource(AFrom, AUnit, APath, AText);
      end);
    if not T.Found then
    begin
      Used := UsedUnitNames(TreeOf(D), At);
      Units := TList<string>.Create();
      Visible := False;
      for Sym in FIndex.TopLevelNamed(Name) do
      begin
        if Sym.Path = D.Path then
          Visible := True;
        for U in Used do
          if SameText(U, Sym.UnitName) then
            Visible := True;
        if (Sym.UnitName <> '') and (Units.IndexOf(Sym.UnitName) < 0) then
          Units.Add(Sym.UnitName);
      end;
      if not Visible then
        for U in Units do
        begin
          It.Text := 'Add ''' + U + ''' to uses clause';
          It.Detail := Name;
          It.Key := 'uses:' + U;
          It.Icon := Icon('intentionBulb');
          SetLength(It.Positions, 0);
          Items.Add(It);
        end;
    end;
  end;
  if Items.Count = 0 then
  begin
    FStatus.SetField(0, 'No intentions here');
    Exit;
  end;
  ShowChooser('Context Actions', '',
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

{ AUnit added to the uses clause the caret's code sees, as one undo step;
  the caret stays on its text. }
procedure THexagramWindow.AddUnitToUsesAtCaret(const AUnit: string);
var
  D: TEditorDoc;
  Ed: TSourceEdit;
  At: Int;
  Caret, P, Q: TCodePos;
begin
  D := FEditors.Active();
  if (D = nil) or D.ReadOnly then
    Exit;
  At := OffsetOfPos(D.Editor, D.Editor.Caret);
  if not AddUnitToUses(TreeOf(D), D.Editor.Text, AUnit, At, Ed) then
    Exit;
  P := PosOfOffset(D.Editor.Text, Ed.Offset);
  Q := PosOfOffset(D.Editor.Text, Ed.Offset + Ed.Length);
  if At >= Ed.Offset + Ed.Length then
    At := At + Length(Ed.Text) - Ed.Length;
  D.Editor.SetSelection(P, Q);
  D.Editor.ReplaceSelection(Ed.Text);
  Caret := PosOfOffset(D.Editor.Text, At);
  D.Editor.SetCaret(Caret.Line, Caret.Col);
  FStatus.SetField(0, 'Added ' + AUnit + ' to the uses clause');
end;

function IsIdentStart(const S: string): Boolean;
begin
  Result := (Length(S) = 1) and ((S[0] = 95) or ((S[0] >= 65) and (S[0] <= 90)) or ((S[0] >= 97) and (S[0] <= 122)));
end;

{ Code > Basic Completion (Ctrl+Space), and as a name or a member is
  typed: the names that fit at the caret (hx.lang.completion) in a list
  under it.  Asked for, with one name that fits, the name is written at
  once. }
procedure THexagramWindow.StartCompletion(AExplicit: Boolean; ASmart: Boolean);
var
  D: TEditorDoc;
  Items: TChooserItems;
  WB: TRectF;
  P: TPointF;
  Units: TUnitSourceFunc;
begin
  CloseCompletion();
  D := FEditors.Active();
  if (D = nil) or D.ReadOnly or not IsPascalPath(D.Path) then
    Exit;
  Units := function [Weak Self] (const AFrom, AUnit: string; out APath, AText: string): Boolean
    begin
      Result := (Self <> nil) and Self.UnitSource(AFrom, AUnit, APath, AText);
    end;
  if ASmart then
    FComp := SmartCompletionAt(D.Path, D.Editor.Text, OffsetOfPos(D.Editor, D.Editor.Caret), Units, TreeOf(D))
  else
    FComp := CompletionAt(D.Path, D.Editor.Text, OffsetOfPos(D.Editor, D.Editor.Caret), Units, TreeOf(D));
  FCompPath := D.Path;
  Items := RankCompletions(FComp.Prefix, FComp.Items);
  if not FComp.Ok or (Items.Count = 0) then
  begin
    if ASmart and not FComp.Ok then
      FStatus.SetField(0, 'No type is expected here')
    else if ASmart then
      FStatus.SetField(0, 'No suggestions of type ' + FComp.Expected)
    else if AExplicit then
      FStatus.SetField(0, 'No suggestions');
    Exit;
  end;
  if AExplicit and (Items.Count = 1) and (FComp.Prefix <> '') then
  begin
    InsertCompletion(StrToInt(Items[0].Key), False);
    Exit;
  end;
  FCompletion := TCompletionPopup.Create(
    procedure [Weak Self] (const AItem: TChooserItem; AReplace: Boolean)
    begin
      if Self <> nil then
        Self.InsertCompletion(StrToInt(AItem.Key), AReplace);
    end);
  FCompletion.SetItems(Items);
  WB := D.Editor.WindowBounds();
  P := D.Editor.PointOf(PosOfOffset(D.Editor.Text, FComp.Start));
  ShowPopup(FCompletion, RectF(WB.Left + P.X, WB.Top + P.Y, 1, D.Editor.LineHeight()), plBelow);
end;

{ After typing in the list's editor: the list narrowed to the name as
  written now, or closed when the caret has left it. }
procedure THexagramWindow.UpdateCompletion();
var
  D: TEditorDoc;
  At, I: Int;
  Prefix: string;
  Items: TChooserItems;
begin
  D := FEditors.Active();
  if (D = nil) or (D.Path <> FCompPath) then
  begin
    CloseCompletion();
    Exit;
  end;
  At := OffsetOfPos(D.Editor, D.Editor.Caret);
  if At < FComp.Start then
  begin
    CloseCompletion();
    Exit;
  end;
  Prefix := Copy(D.Editor.Text, FComp.Start, At - FComp.Start);
  for I := 0 to Length(Prefix) - 1 do
    if not IsWordByte(Prefix[I]) then
    begin
      CloseCompletion();
      Exit;
    end;
  Items := RankCompletions(Prefix, FComp.Items);
  if Items.Count = 0 then
    CloseCompletion()
  else
    FCompletion.SetItems(Items);
end;

procedure THexagramWindow.CloseCompletion();
begin
  if (FCompletion <> nil) and FCompletion.IsOpen() then
    FCompletion.Close();
  FCompletion := nil;
end;

function THexagramWindow.CompletionKey(const E: TKeyEvent): Boolean;
begin
  Result := (FCompletion <> nil) and FCompletion.IsOpen() and FCompletion.HandleKey(E);
  if (FCompletion <> nil) and not FCompletion.IsOpen() then
    FCompletion := nil;
end;

{ A character typed: the open list follows it; a dot, or the first letter
  of a name, opens one. }
procedure THexagramWindow.CompletionTyped(ADoc: TEditorDoc);
var
  At: Int;
begin
  if FCompInserting then
    Exit;
  if (FCompletion <> nil) and FCompletion.IsOpen() then
  begin
    UpdateCompletion();
    { A dot ends the name: its members follow. }
    if (FCompletion <> nil) or (FLastInsert <> '.') then
      Exit;
  end;
  FCompletion := nil;
  if ADoc.ReadOnly or (FLastInsert = '') then
    Exit;
  At := OffsetOfPos(ADoc.Editor, ADoc.Editor.Caret);
  if (FLastInsert = '.') or (IsIdentStart(FLastInsert) and
    ((At < 2) or not IsWordByte(ADoc.Editor.Text[At - 2]))) then
    StartCompletion(False);
end;

{ The chosen name written over what was typed of it (Tab: over the rest
  of the name after the caret too); a routine's call gets its
  parentheses, the caret between them when it takes arguments (Blaise
  writes () on every call). }
procedure THexagramWindow.InsertCompletion(AIndex: Int; AReplace: Boolean);
var
  D: TEditorDoc;
  It: TNameItem;
  Text, Ins, Before: string;
  At, EndAt, CaretAt, I: Int;
  Call: Boolean;
  Caret: TCodePos;
begin
  CloseCompletion();
  D := FEditors.Active();
  if (D = nil) or (D.Path <> FCompPath) or (AIndex < 0) or (AIndex >= FComp.Items.Count) then
    Exit;
  It := FComp.Items[AIndex];
  Text := D.Editor.Text;
  At := OffsetOfPos(D.Editor, D.Editor.Caret);
  EndAt := At;
  if AReplace then
    while (EndAt < Length(Text)) and IsWordByte(Text[EndAt]) do
      EndAt := EndAt + 1;
  Ins := It.Name;
  CaretAt := FComp.Start + Length(Ins);
  Call := (It.Kind in [nkRoutine, nkMethod]) and not ((EndAt < Length(Text)) and (Text[EndAt] = Ord('(')));
  if Call then
  begin
    { Not where a routine is declared: procedure TFoo.| }
    I := FComp.Start - 1;
    while (I >= 0) and (IsWordByte(Text[I]) or (Text[I] = Ord('.')) or (Text[I] = 32)) do
      I := I - 1;
    Before := LowerCase(Trim(Copy(Text, I + 1, FComp.Start - I - 1)));
    if (Pos('procedure', Before) = 0) or (Pos('function', Before) = 0) or (Pos('constructor', Before) = 0) or
      (Pos('destructor', Before) = 0) then
      Call := False;
  end;
  if Call then
  begin
    Ins := Ins + '()';
    if It.Params then
      CaretAt := CaretAt + 1
    else
      CaretAt := CaretAt + 2;
  end;
  FCompInserting := True;
  try
    D.Editor.SetSelection(PosOfOffset(Text, FComp.Start), PosOfOffset(Text, EndAt));
    D.Editor.ReplaceSelection(Ins);
    Caret := PosOfOffset(D.Editor.Text, CaretAt);
    D.Editor.SetCaret(Caret.Line, Caret.Col);
  finally
    FCompInserting := False;
  end;
  if Call and It.Params then
    ShowParameterInfo(False);
end;

function THexagramWindow.UnitFinder(): TUnitSourceFunc;
begin
  Result := function [Weak Self] (const AFrom, AUnit: string; out APath, AText: string): Boolean
    begin
      Result := (Self <> nil) and Self.UnitSource(AFrom, AUnit, APath, AText);
    end;
end;

{ The window rectangle of the text at AOffset: its line's height. }
function THexagramWindow.AnchorAt(ADoc: TEditorDoc; AOffset: Int): TRectF;
var
  WB: TRectF;
  P: TPointF;
begin
  WB := ADoc.Editor.WindowBounds();
  P := ADoc.Editor.PointOf(PosOfOffset(ADoc.Editor.Text, AOffset));
  Result := RectF(WB.Left + P.X, WB.Top + P.Y, 1, ADoc.Editor.LineHeight());
end;

function THexagramWindow.ParameterInfo(): TParameterInfoPopup;
begin
  Result := nil;
  if (FParamInfo <> nil) and FParamInfo.IsOpen() then
    Result := FParamInfo;
end;

function THexagramWindow.QuickDocumentation(): TQuickDocPopup;
begin
  Result := nil;
  if (FQuickDoc <> nil) and FQuickDoc.IsOpen() then
    Result := FQuickDoc;
end;

{ Code > Parameter Info (Ctrl+P), and when a call's parentheses open: the
  signatures of the routine called, above the call, the argument the caret
  is in marked; it follows the caret until it leaves the parentheses. }
procedure THexagramWindow.ShowParameterInfo(AExplicit: Boolean);
var
  D: TEditorDoc;
  I: TParameterInfo;
begin
  CloseParameterInfo();
  D := FEditors.Active();
  if (D = nil) or not IsPascalPath(D.Path) then
    Exit;
  I := ParameterInfoAt(D.Path, D.Editor.Text, OffsetOfPos(D.Editor, D.Editor.Caret), UnitFinder());
  if not I.Ok then
  begin
    if AExplicit then
      FStatus.SetField(0, 'No parameters to show here');
    Exit;
  end;
  FParamInfo := TParameterInfoPopup.Create(I);
  ShowPopup(FParamInfo, AnchorAt(D, I.Open), plAbove);
end;

procedure THexagramWindow.UpdateParameterInfo();
var
  D: TEditorDoc;
  I: TParameterInfo;
begin
  if ParameterInfo() = nil then
  begin
    FParamInfo := nil;
    Exit;
  end;
  D := FEditors.Active();
  if D = nil then
  begin
    CloseParameterInfo();
    Exit;
  end;
  I := ParameterInfoAt(D.Path, D.Editor.Text, OffsetOfPos(D.Editor, D.Editor.Caret), UnitFinder());
  if not I.Ok or (I.Open <> FParamInfo.Info.Open) then
    CloseParameterInfo()
  else
    FParamInfo.SetInfo(I);
end;

procedure THexagramWindow.CloseParameterInfo();
begin
  if ParameterInfo() <> nil then
    FParamInfo.Close();
  FParamInfo := nil;
end;

{ ------------------------------------------------------------------------
  Generate, Override and Implement Methods, Class Completion. }

function THexagramWindow.PascalEditorFocused(): Boolean;
var
  D: TEditorDoc;
begin
  D := FEditors.Active();
  Result := (D <> nil) and IsPascalPath(D.Path) and D.Editor.HasFocus();
end;

{ AEdits (offsets in ADoc's text, not overlapping) as one undo step; the
  caret stays on its text. }
procedure THexagramWindow.ApplySourceEdits(ADoc: TEditorDoc; AEdits: TList<TSourceEdit>);
var
  E: TCodeEditor;
  Order: TList<Int>;
  I, J, Caret: Int;
  Ed: TSourceEdit;
  Text: string;
  P: TCodePos;
begin
  E := ADoc.Editor;
  Caret := OffsetOfPos(E, E.Caret);
  { The last first, so the offsets before it still hold. }
  Order := TList<Int>.Create();
  for I := 0 to AEdits.Count - 1 do
  begin
    J := 0;
    while (J < Order.Count) and (AEdits[Order[J]].Offset > AEdits[I].Offset) do
      J := J + 1;
    Order.Insert(J, I);
  end;
  E.Document.BeginGroup();
  try
    for I := 0 to Order.Count - 1 do
    begin
      Ed := AEdits[Order[I]];
      Text := E.Text;
      E.SetSelection(PosOfOffset(Text, Ed.Offset), PosOfOffset(Text, Ed.Offset + Ed.Length));
      E.ReplaceSelection(Ed.Text);
      if Ed.Offset < Caret then
        Caret := Caret + Length(Ed.Text) - Ed.Length;
    end;
  finally
    E.Document.EndGroup();
  end;
  P := PosOfOffset(E.Text, Caret);
  E.SetSelection(P, P);
end;

procedure THexagramWindow.ShowGenerateMenu();
var
  D: TEditorDoc;
  M: TMenu;
  P: TPointF;
begin
  D := FEditors.Active();
  if (D = nil) or D.ReadOnly or not IsPascalPath(D.Path) then
    Exit;
  if ClassNameAt(TreeOf(D), OffsetOfPos(D.Editor, D.Editor.Caret)) = '' then
  begin
    FStatus.SetField(0, 'Nothing to generate here: not in a class');
    Exit;
  end;
  M := TMenu.Create('Generate');
  M.Add('Constructor', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.GenerateMember(False);
    end);
  M.Add('Destructor', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.GenerateMember(True);
    end);
  M.Add('Override Methods…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowOverrideMethods();
    end);
  M.Add('Implement Methods…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ImplementMethodsAtCaret();
    end);
  P := D.Editor.PointOf(D.Editor.Caret);
  ShowContextMenu(D.Editor, M, PointF(P.X, P.Y + D.Editor.LineHeight()));
end;

procedure THexagramWindow.GenerateMember(ADestructor: Boolean);
var
  D: TEditorDoc;
  Edits: TList<TSourceEdit>;
  At: Int;
  Cls: string;
begin
  D := FEditors.Active();
  if (D = nil) or D.ReadOnly then
    Exit;
  At := OffsetOfPos(D.Editor, D.Editor.Caret);
  Cls := ClassNameAt(TreeOf(D), At);
  if ADestructor then
    Edits := GenerateDestructor(TreeOf(D), D.Editor.Text, At)
  else
    Edits := GenerateConstructor(TreeOf(D), D.Editor.Text, At);
  if Edits.Count = 0 then
  begin
    if ADestructor then
      FStatus.SetField(0, Cls + ' has a Destroy already')
    else
      FStatus.SetField(0, Cls + ' has a Create already');
    Exit;
  end;
  ApplySourceEdits(D, Edits);
end;

function SigText(const ASig: TMethodSig): string;
var
  I: Int;
begin
  Result := ASig.Name + '(';
  for I := 0 to ASig.Params.Count - 1 do
  begin
    if I > 0 then
      Result := Result + '; ';
    Result := Result + ASig.Params[I];
  end;
  Result := Result + ')';
  if ASig.ResultType <> '' then
    Result := Result + ': ' + ASig.ResultType;
end;

procedure THexagramWindow.ShowOverrideMethods();
var
  D: TEditorDoc;
  Items: TChooserItems;
  It: TChooserItem;
  I: Int;
begin
  D := FEditors.Active();
  if (D = nil) or D.ReadOnly or not IsPascalPath(D.Path) then
    Exit;
  FOverrides := OverridableMethods(D.Path, D.Editor.Text, OffsetOfPos(D.Editor, D.Editor.Caret), UnitFinder());
  if FOverrides.Count = 0 then
  begin
    FStatus.SetField(0, 'No methods to override');
    Exit;
  end;
  Items := TChooserItems.Create();
  SetLength(It.Positions, 0);
  It.Icon := Icon('method');
  if FOverrides.Count > 1 then
  begin
    It.Text := 'All methods';
    It.Detail := IntToStr(FOverrides.Count) + ' methods';
    It.Key := 'override:-1';
    Items.Add(It);
  end;
  for I := 0 to FOverrides.Count - 1 do
  begin
    It.Text := SigText(FOverrides[I]);
    It.Detail := FOverrides[I].Owner;
    It.Key := 'override:' + IntToStr(I);
    Items.Add(It);
  end;
  ShowChooser('Override Methods', '',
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

{ The chosen override (AIndex in FOverrides; -1 for all). }
procedure THexagramWindow.OverrideChosen(AIndex: Int);
var
  D: TEditorDoc;
  Chosen: TList<TMethodSig>;
  I: Int;
begin
  D := FEditors.Active();
  if (D = nil) or D.ReadOnly or (FOverrides = nil) or (AIndex >= FOverrides.Count) then
    Exit;
  Chosen := TList<TMethodSig>.Create();
  if AIndex < 0 then
    for I := 0 to FOverrides.Count - 1 do
      Chosen.Add(FOverrides[I])
  else
    Chosen.Add(FOverrides[AIndex]);
  ApplySourceEdits(D, OverrideMethods(TreeOf(D), D.Editor.Text, OffsetOfPos(D.Editor, D.Editor.Caret), Chosen));
  if Chosen.Count = 1 then
    FStatus.SetField(0, 'Overrode ' + Chosen[0].Name)
  else
    FStatus.SetField(0, 'Overrode ' + IntToStr(Chosen.Count) + ' methods');
end;

procedure THexagramWindow.ImplementMethodsAtCaret();
var
  D: TEditorDoc;
  Sigs: TList<TMethodSig>;
  At: Int;
begin
  D := FEditors.Active();
  if (D = nil) or D.ReadOnly or not IsPascalPath(D.Path) then
    Exit;
  At := OffsetOfPos(D.Editor, D.Editor.Caret);
  Sigs := UnimplementedMethods(D.Path, D.Editor.Text, At, UnitFinder());
  if Sigs.Count = 0 then
  begin
    FStatus.SetField(0, 'No methods to implement');
    Exit;
  end;
  ApplySourceEdits(D, ImplementMethods(TreeOf(D), D.Editor.Text, At, Sigs));
  if Sigs.Count = 1 then
    FStatus.SetField(0, 'Implemented 1 method')
  else
    FStatus.SetField(0, 'Implemented ' + IntToStr(Sigs.Count) + ' methods');
end;

procedure THexagramWindow.ClassCompletionAtCaret();
var
  D: TEditorDoc;
  Edits: TList<TSourceEdit>;
  At: Int;
  Cls: string;
begin
  D := FEditors.Active();
  if (D = nil) or D.ReadOnly or not IsPascalPath(D.Path) then
    Exit;
  At := OffsetOfPos(D.Editor, D.Editor.Caret);
  Cls := ClassNameAt(TreeOf(D), At);
  if Cls = '' then
  begin
    FStatus.SetField(0, 'Class Completion: not in a class');
    Exit;
  end;
  Edits := ClassCompletion(TreeOf(D), D.Editor.Text, At);
  if Edits.Count = 0 then
  begin
    FStatus.SetField(0, 'Nothing to complete in ' + Cls);
    Exit;
  end;
  ApplySourceEdits(D, Edits);
  FStatus.SetField(0, 'Completed ' + Cls);
end;

{ ------------------------------------------------------------------------
  Live templates. }

function THexagramWindow.TemplateKey(const E: TKeyEvent): Boolean;
begin
  Result := False;
  if (E.Key = kcEscape) and (FTplStops <> nil) then
  begin
    { Ends the template; the key goes on (closing a popup). }
    FTplStops := nil;
    Exit(False);
  end;
  if (E.Key <> kcTab) or (ShortcutModifiers(E.Modifiers) <> []) then
    Exit;
  if (FTplStops <> nil) and (FEditors.Active() <> nil) and (FEditors.Active().Path = FTplPath) then
  begin
    CloseCompletion();
    NextTemplateStop();
    Exit(True);
  end;
  FTplStops := nil;
  if ExpandAbbreviationAtCaret() then
  begin
    CloseCompletion();
    Result := True;
  end;
end;

{ The indentation of the line holding AOffset. }
function LineIndent(const AText: string; AOffset: Int): string;
var
  S, E: Int;
begin
  S := AOffset;
  while (S > 0) and (AText[S - 1] <> 10) do
    S := S - 1;
  E := S;
  while (E < Length(AText)) and ((AText[E] = 32) or (AText[E] = 9)) do
    E := E + 1;
  Result := Copy(AText, S, E - S);
end;

function THexagramWindow.ExpandAbbreviationAtCaret(): Boolean;
var
  D: TEditorDoc;
  Text, Word: string;
  At, S: Int;
  T: TLiveTemplate;
begin
  Result := False;
  D := FEditors.Active();
  if (D = nil) or D.ReadOnly or not IsPascalPath(D.Path) or (D.Editor.SelectedText() <> '') then
    Exit;
  Text := D.Editor.Text;
  At := OffsetOfPos(D.Editor, D.Editor.Caret);
  S := At;
  while (S > 0) and IsWordByte(Text[S - 1]) do
    S := S - 1;
  if (S = At) or ((S > 0) and (Text[S - 1] = Ord('.'))) then
    Exit;
  Word := Copy(Text, S, At - S);
  if not FindTemplate(PascalTemplates(), Word, T) then
    Exit;
  ApplyExpansion(D, S, At, ExpandTemplate(T, LineIndent(Text, S), ''));
  Result := True;
end;

{ AExpansion in place of AStart..AEnd as one undo step; the first stop
  selected. }
procedure THexagramWindow.ApplyExpansion(ADoc: TEditorDoc; AStart, AEnd: Int; const AExpansion: TExpansion);
var
  E: TCodeEditor;
  Text: string;
  St: TTemplateStop;
  I: Int;
begin
  E := ADoc.Editor;
  Text := E.Text;
  E.Document.BeginGroup();
  try
    E.SetSelection(PosOfOffset(Text, AStart), PosOfOffset(Text, AEnd));
    E.ReplaceSelection(AExpansion.Text);
  finally
    E.Document.EndGroup();
  end;
  FTplStops := TList<TTemplateStop>.Create();
  for St in AExpansion.Stops do
    FTplStops.Add(St);
  for I := 0 to FTplStops.Count - 1 do
  begin
    St := FTplStops[I];
    St.Offset := St.Offset + AStart;
    FTplStops[I] := St;
  end;
  FTplPath := ADoc.Path;
  FTplIndex := -1;
  NextTemplateStop();
end;

{ The next stop selected; what was typed at the stop before moves the
  ones after it.  The last (the template's end) ends it. }
procedure THexagramWindow.NextTemplateStop();
var
  D: TEditorDoc;
  Text: string;
  Delta, J: Int;
  St: TTemplateStop;
begin
  D := FEditors.Active();
  if (D = nil) or (FTplStops = nil) or (D.Path <> FTplPath) then
  begin
    FTplStops := nil;
    Exit;
  end;
  Text := D.Editor.Text;
  if FTplIndex >= 0 then
  begin
    Delta := Length(Text) - FTplLength;
    for J := FTplIndex + 1 to FTplStops.Count - 1 do
    begin
      St := FTplStops[J];
      St.Offset := St.Offset + Delta;
      FTplStops[J] := St;
    end;
  end;
  FTplIndex := FTplIndex + 1;
  St := FTplStops[FTplIndex];
  D.Editor.SetSelection(PosOfOffset(Text, St.Offset), PosOfOffset(Text, St.Offset + St.Length));
  FTplLength := Length(Text);
  if FTplIndex >= FTplStops.Count - 1 then
    FTplStops := nil;
end;

procedure THexagramWindow.ShowLiveTemplates(ASurround: Boolean);
var
  D: TEditorDoc;
  Items: TChooserItems;
  It: TChooserItem;
  T: TLiveTemplate;
  Title: string;
begin
  D := FEditors.Active();
  if (D = nil) or D.ReadOnly or not IsPascalPath(D.Path) then
    Exit;
  Items := TChooserItems.Create();
  SetLength(It.Positions, 0);
  It.Icon := Icon('intentionBulb');
  for T in PascalTemplates() do
    if not ASurround or T.Surrounds then
    begin
      It.Text := T.Abbreviation;
      It.Detail := T.Description;
      if ASurround then
        It.Key := 'surround:' + T.Abbreviation
      else
        It.Key := 'template:' + T.Abbreviation;
      Items.Add(It);
    end;
  Title := 'Insert Live Template';
  if ASurround then
    Title := 'Surround With';
  ShowChooser(Title, '',
    function (const APattern: string): TChooserItems
    var
      C: TChooserItem;
    begin
      Result := TChooserItems.Create();
      for C in Items do
        if (APattern = '') or (Pos(LowerCase(APattern), LowerCase(C.Text + ' ' + C.Detail)) >= 0) then
          Result.Add(C);
    end, False);
end;

procedure THexagramWindow.InsertLiveTemplate(const AAbbreviation: string);
var
  D: TEditorDoc;
  T: TLiveTemplate;
  S, E: Int;
begin
  D := FEditors.Active();
  if (D = nil) or D.ReadOnly or not FindTemplate(PascalTemplates(), AAbbreviation, T) then
    Exit;
  S := OffsetOfPos(D.Editor, D.Editor.Anchor);
  E := OffsetOfPos(D.Editor, D.Editor.Caret);
  if S > E then
  begin
    S := S + E;
    E := S - E;
    S := S - E;
  end;
  ApplyExpansion(D, S, E, ExpandTemplate(T, LineIndent(D.Editor.Text, S), ''));
end;

{ The selection's lines (the caret's line without one) in the template. }
procedure THexagramWindow.SurroundWith(const AAbbreviation: string);
var
  D: TEditorDoc;
  T: TLiveTemplate;
  First, Last: TCodePos;
  S, E: Int;
  Text: string;
begin
  D := FEditors.Active();
  if (D = nil) or D.ReadOnly or not FindTemplate(PascalTemplates(), AAbbreviation, T) then
    Exit;
  First := D.Editor.Anchor;
  Last := D.Editor.Caret;
  if (Last.Line < First.Line) or ((Last.Line = First.Line) and (Last.Col < First.Col)) then
  begin
    First := D.Editor.Caret;
    Last := D.Editor.Anchor;
  end;
  { A selection ending at a line's start leaves that line out. }
  if (Last.Col = 0) and (Last.Line > First.Line) then
    Last := CodePos(Last.Line - 1, 0);
  Text := D.Editor.Text;
  S := OffsetOfPos(D.Editor, CodePos(First.Line, 0));
  E := OffsetOfPos(D.Editor, CodePos(Last.Line, 0));
  while (E < Length(Text)) and (Text[E] <> 10) do
    E := E + 1;
  ApplyExpansion(D, S, E, SurroundLines(T, Copy(Text, S, E - S)));
end;

{ Quick Documentation: the declaration of the name at the caret as
  written, where it is declared, and the comment before it, under the
  caret until it moves. }
procedure THexagramWindow.ShowQuickDocumentation();
var
  D: TEditorDoc;
  Doc: TDocumentation;
begin
  CloseQuickDocumentation();
  CloseQuickDefinition();
  D := FEditors.Active();
  if (D = nil) or not IsPascalPath(D.Path) then
    Exit;
  Doc := DocumentationAt(D.Path, D.Editor.Text, OffsetOfPos(D.Editor, D.Editor.Caret), UnitFinder());
  if not Doc.Ok then
  begin
    FStatus.SetField(0, 'No documentation found');
    Exit;
  end;
  FQuickDoc := TQuickDocPopup.Create(Doc);
  ShowPopup(FQuickDoc, AnchorAt(D, OffsetOfPos(D.Editor, D.Editor.Caret)), plBelow);
end;

procedure THexagramWindow.CloseQuickDocumentation();
begin
  if QuickDocumentation() <> nil then
    FQuickDoc.Close();
  FQuickDoc := nil;
end;

function THexagramWindow.QuickDefinition(): TQuickDefinitionPopup;
begin
  Result := nil;
  if (FQuickDef <> nil) and FQuickDef.IsOpen() then
    Result := FQuickDef;
end;

procedure THexagramWindow.ShowQuickDefinition();
var
  D: TEditorDoc;
  Def: TDefinition;
begin
  CloseQuickDefinition();
  CloseQuickDocumentation();
  D := FEditors.Active();
  if (D = nil) or not IsPascalPath(D.Path) then
    Exit;
  Def := DefinitionAt(D.Path, D.Editor.Text, OffsetOfPos(D.Editor, D.Editor.Caret), UnitFinder());
  if not Def.Ok then
  begin
    FStatus.SetField(0, 'No definition found');
    Exit;
  end;
  FQuickDef := TQuickDefinitionPopup.Create(Def);
  ShowPopup(FQuickDef, AnchorAt(D, OffsetOfPos(D.Editor, D.Editor.Caret)), plBelow);
end;

procedure THexagramWindow.CloseQuickDefinition();
begin
  if QuickDefinition() <> nil then
    FQuickDef.Close();
  FQuickDef := nil;
end;

function THexagramWindow.FileProblems(ADoc: TEditorDoc): TList<TDiagnostic>;
var
  I, J: Int;
  Errs: TList<TSyntaxError>;
  At: TCodePos;
  Dg, T: TDiagnostic;
begin
  Result := TList<TDiagnostic>.Create();
  for I := 0 to FProblems.Count - 1 do
    if FProblems[I].Path = ADoc.Path then
      Result.Add(FProblems[I]);
  if FSyntaxErrors.TryGetValue(ADoc.Path, Errs) then
    for I := 0 to Errs.Count - 1 do
    begin
      At := PosOfOffset(ADoc.Editor.Text, Errs[I].Offset);
      Dg.Severity := dsError;
      Dg.Message := Errs[I].Message;
      Dg.Path := ADoc.Path;
      Dg.Unit_ := '';
      Dg.Line := At.Line;
      Dg.Col := At.Col;
      Result.Add(Dg);
    end;
  { In text order (an insertion sort: a file has few). }
  for I := 1 to Result.Count - 1 do
  begin
    T := Result[I];
    J := I - 1;
    while (J >= 0) and ((Result[J].Line > T.Line) or ((Result[J].Line = T.Line) and (Result[J].Col > T.Col))) do
    begin
      Result[J + 1] := Result[J];
      J := J - 1;
    end;
    Result[J + 1] := T;
  end;
end;

procedure THexagramWindow.RefreshProblemsPanel();
var
  D: TEditorDoc;
begin
  if FProblemsPanel = nil then
    Exit;
  D := FEditors.Active();
  if D = nil then
    FProblemsPanel.ShowFile('', TList<TDiagnostic>.Create())
  else
    FProblemsPanel.ShowFile(D.Path, FileProblems(D));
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

procedure THexagramWindow.AddCaretsToLineEnds();
var
  D: TEditorDoc;
  A, B: TCodePos;
  I, Last: Int;
begin
  D := FEditors.Active();
  if D = nil then
    Exit;
  A := D.Editor.Anchor;
  B := D.Editor.Caret;
  if B < A then
  begin
    A := D.Editor.Caret;
    B := D.Editor.Anchor;
  end;
  Last := B.Line;
  { A selection ending at a line's start does not take that line. }
  if (B.Col = 0) and (B.Line > A.Line) then
    Last := Last - 1;
  D.Editor.SetCaret(A.Line, Length(D.Editor.Line(A.Line)));
  for I := A.Line + 1 to Last do
    D.Editor.AddCaret(CodePos(I, Length(D.Editor.Line(I))), CodePos(I, Length(D.Editor.Line(I))));
end;

procedure THexagramWindow.CloneCaret(ADelta: Int);
var
  D: TEditorDoc;
  P: TCodePos;
  Line: Int;
begin
  D := FEditors.Active();
  if D = nil then
    Exit;
  if ADelta < 0 then
    P := D.Editor.CaretPos(0)
  else
    P := D.Editor.CaretPos(D.Editor.CaretCount() - 1);
  Line := P.Line + ADelta;
  if (Line < 0) or (Line >= D.Editor.LineCount()) then
    Exit;
  P := CodePos(Line, MinI(Int32(P.Col), Int32(Length(D.Editor.Line(Line)))));
  D.Editor.AddCaret(P, P);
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
  J := FVcsJob;
  FVcsJob := nil;
  FVcs := nil;
  if J <> nil then
    J.WaitFor();
  if FGitJobs <> nil then
  begin
    for J in FGitJobs do
      J.WaitFor();
    FGitJobs.Clear();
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
    function (const AFrom, AUnit: string; out P, AT: string): Boolean
    begin
      Result := Self.UnitSource(AFrom, AUnit, P, AT);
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
    function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Self.UnitSource(AFrom, AUnit, APath, AText);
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
    function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Self.UnitSource(AFrom, AUnit, APath, AText);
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
    function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Self.UnitSource(AFrom, AUnit, APath, AText);
    end);
  if (AName = '') or not T.Found then
  begin
    FStatus.SetField(0, 'Cannot find the declaration');
    Exit;
  end;
  { The declaration's own spelling. }
  DeclText := Text;
  if (T.Path = D.Path) or SourceText(T.Path, DeclText) then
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

{ --- File > Local History ------------------------------------------------- }

function THexagramWindow.HistoryDialog(): TLocalHistoryDialog;
begin
  Result := FHistoryDialog;
end;

{ Keep APath's editor text as a revision (not a library's). }
procedure THexagramWindow.RecordRevision(const APath, ACaption: string);
var
  D: TEditorDoc;
begin
  D := FEditors.DocOf(APath);
  if (D = nil) or D.ReadOnly then
    Exit;
  try
    FLocalHistory.Add(APath, D.Editor.Text, ACaption, FClock());
  except
    on E: EFileError do
      ;
  end;
end;

procedure THexagramWindow.ShowLocalHistory(const APath: string; ARevisionId: Int);
var
  D: TEditorDoc;
  Revs: TList<TRevision>;
  I: Int;
begin
  D := FEditors.DocOf(APath);
  if (D = nil) or D.ReadOnly or (FHistoryDialog <> nil) then
    Exit;
  FHistoryDialog := TLocalHistoryDialog.Create(APath, D.Editor.Text, FLocalHistory);
  if ARevisionId >= 0 then
  begin
    Revs := FLocalHistory.Revisions(APath);
    for I := 0 to Revs.Count - 1 do
      if Revs[I].Id = ARevisionId then
        FHistoryDialog.Choose(I);
  end;
  FHistoryDialog.OnRevert := procedure [Weak Self] (const AText: string)
    begin
      if Self <> nil then
        Self.RevertTo(APath, AText);
    end;
  FHistoryDialog.OnResult := procedure [Weak Self] (AResult: TDialogResult)
    begin
      if Self <> nil then
        Self.FHistoryDialog := nil;
    end;
  FHistoryDialog.ShowIn(Self);
end;

{ Put AText in APath's editor as one undo step, keeping the text it had
  as a revision first. }
procedure THexagramWindow.RevertTo(const APath, AText: string);
var
  D: TEditorDoc;
  Old: string;
  Head, Tail: Int;
  Edits: TList<TSourceEdit>;
begin
  D := FEditors.DocOf(APath);
  if (D = nil) or D.ReadOnly then
    Exit;
  Old := D.Editor.Text;
  if Old = AText then
    Exit;
  RecordRevision(APath, 'Before revert');
  { Only the part that differs is replaced, so the caret stays put. }
  Head := 0;
  while (Head < Length(Old)) and (Head < Length(AText)) and (Old[Head] = AText[Head]) do
    Head := Head + 1;
  Tail := 0;
  while (Tail < Length(Old) - Head) and (Tail < Length(AText) - Head) and
    (Old[Length(Old) - 1 - Tail] = AText[Length(AText) - 1 - Tail]) do
    Tail := Tail + 1;
  Edits := TList<TSourceEdit>.Create();
  Edits.Add(SourceEdit(Head, Length(Old) - Head - Tail, Copy(AText, Head, Length(AText) - Head - Tail)));
  ApplySourceEdits(D, Edits);
end;

procedure THexagramWindow.ShowRecentChanges();
var
  Items: TChooserItems;
  It: TChooserItem;
  C: TRecentChange;
begin
  Items := TChooserItems.Create();
  SetLength(It.Positions, 0);
  It.Icon := Icon('history');
  for C in FLocalHistory.RecentChanges(100) do
  begin
    It.Text := BaseName(C.Path);
    It.Detail := RevisionTime(C.Revision.Time) + '  ' + C.Revision.Caption;
    It.Key := 'history:' + IntToStr(C.Revision.Id) + ':' + C.Path;
    Items.Add(It);
  end;
  ShowChooser('Recent Changes', '',
    function (const APattern: string): TChooserItems
    var
      X: TChooserItem;
    begin
      Result := TChooserItems.Create();
      for X in Items do
        if (APattern = '') or (Pos(LowerCase(APattern), LowerCase(X.Text + ' ' + X.Detail)) >= 0) then
          Result.Add(X);
    end, False);
end;

{ --- Refactor > Rename ---------------------------------------------------- }

function THexagramWindow.RenameDialog(): TRenameDialog;
begin
  Result := FRenameDialog;
end;

{ APath's text: its editor's when it is open, else the file's. }
function THexagramWindow.FileTextOf(const APath: string; out AText: string): Boolean;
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

{ A library's or the toolchain's source: never renamed in. }
function THexagramWindow.OutsideProject(const APath: string): Boolean;
begin
  Result := IsLibraryPath(FProject, APath) or InToolchain(APath);
end;

{ Shift+F6: the dialog for the name at the caret, or why it cannot be
  renamed in the status bar. }
procedure THexagramWindow.RenameAtCaret();
var
  D: TEditorDoc;
  Name, Kind, Why, What, Path: string;
  At: Int;
begin
  D := FEditors.Active();
  if (D = nil) or not IsPascalPath(D.Path) then
    Exit;
  if FIndex = nil then
  begin
    FStatus.SetField(0, 'Indexing: rename is available when it is done');
    Exit;
  end;
  At := OffsetOfPos(D.Editor, D.Editor.Caret);
  Path := D.Path;
  Why := RenameSubject(FIndex, Path, D.Editor.Text, At,
    function [Weak Self] (const APath: string; out AText: string): Boolean
    begin
      Result := (Self <> nil) and Self.FileTextOf(APath, AText);
    end,
    function [Weak Self] (const APath: string): Boolean
    begin
      Result := (Self = nil) or Self.OutsideProject(APath);
    end, Name, Kind);
  if Why <> '' then
  begin
    FStatus.SetField(0, Why);
    Exit;
  end;
  What := Name;
  if Kind <> '' then
    What := Kind + ' ' + Name;
  FRenameDialog := TRenameDialog.Create(What, Name);
  FRenameDialog.OnResult := procedure [Weak Self] (AResult: TDialogResult)
    var
      NewName: string;
    begin
      if (Self = nil) or (Self.FRenameDialog = nil) then
        Exit;
      NewName := Self.FRenameDialog.NewName();
      Self.FRenameDialog := nil;
      if AResult = drOK then
        Self.DoRename(Path, At, NewName, False)
      else if AResult = drYes then
        Self.DoRename(Path, At, NewName, True);
    end;
  FRenameDialog.ShowIn(Self);
end;

procedure THexagramWindow.DoRename(const APath: string; AOffset: Int; const ANewName: string; APreview: Boolean);
var
  Text, Summary: string;
  Plan: TRenamePlan;
begin
  if not FileTextOf(APath, Text) then
    Exit;
  Plan := PlanRename(FIndex, APath, Text, AOffset, ANewName,
    function [Weak Self] (const P: string; out AText: string): Boolean
    begin
      Result := (Self <> nil) and Self.FileTextOf(P, AText);
    end,
    function [Weak Self] (const P: string): Boolean
    begin
      Result := (Self = nil) or Self.OutsideProject(P);
    end);
  if not Plan.Ok then
  begin
    FStatus.SetField(0, Plan.Problem);
    Exit;
  end;
  if not APreview then
  begin
    ApplyRename(Plan);
    Exit;
  end;
  Summary := 'Rename ' + Plan.OldName + ' to ' + Plan.NewName + ': ' + IntToStr(Plan.Hits.Count) + ' places in ' +
    IntToStr(Plan.Offsets.Count) + ' files';
  if Plan.Offsets.Count = 1 then
    Summary := 'Rename ' + Plan.OldName + ' to ' + Plan.NewName + ': ' + IntToStr(Plan.Hits.Count) +
      ' places in 1 file';
  ShowBottom(0);
  FFind.ShowHits(Plan.Hits, Summary);
  FFind.OfferAction('Do Refactor', procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ApplyRename(Plan);
    end);
end;

{ Every file the plan names: an open one in its editor (one undo step),
  any other written; the index follows. }
procedure THexagramWindow.ApplyRename(const APlan: TRenamePlan);
var
  Path, Text: string;
  Doc: TEditorDoc;
  E: TCodeEditor;
  Offs: TList<Int>;
  I, Caret, Shift, Places: Int;
begin
  Places := 0;
  for Path in APlan.Offsets.Keys() do
  begin
    Offs := APlan.Offsets[Path];
    Places := Places + Offs.Count;
    Doc := FEditors.DocOf(Path);
    if Doc <> nil then
    begin
      E := Doc.Editor;
      Caret := OffsetOfPos(E, E.Caret);
      Shift := 0;
      E.Document.BeginGroup();
      try
        for I := Offs.Count - 1 downto 0 do
        begin
          Text := E.Text;
          E.SetSelection(PosOfOffset(Text, Offs[I]), PosOfOffset(Text, Offs[I] + Length(APlan.OldName)));
          E.ReplaceSelection(APlan.NewName);
          if Offs[I] < Caret then
            Shift := Shift + Length(APlan.NewName) - Length(APlan.OldName);
        end;
      finally
        E.Document.EndGroup();
      end;
      Text := E.Text;
      E.SetSelection(PosOfOffset(Text, Caret + Shift), PosOfOffset(Text, Caret + Shift));
      if FIndex <> nil then
        FIndex.Update(Path, Text);
    end
    else if FileTextOf(Path, Text) then
    begin
      Text := RenamedText(Text, APlan, Path);
      FFs.WriteText(Path, Text);
      if FIndex <> nil then
        FIndex.Update(Path, Text);
    end;
  end;
  if APlan.Offsets.Count = 1 then
    FStatus.SetField(0, 'Renamed ' + APlan.OldName + ' to ' + APlan.NewName + ': ' + IntToStr(Places) +
      ' places in 1 file')
  else
    FStatus.SetField(0, 'Renamed ' + APlan.OldName + ' to ' + APlan.NewName + ': ' + IntToStr(Places) +
      ' places in ' + IntToStr(APlan.Offsets.Count) + ' files');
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

function THexagramWindow.UnitSource(const AFromPath, AUnitName: string; out APath, AText: string): Boolean;
var
  I, J, Best, Shared: Int;
  B, N, Found: string;
  Names: array of string;
begin
  Result := False;
  N := LowerCase(AUnitName);
  { The project's file of that name nearest AFromPath: its own module's
    when several modules have one (hx.core.paths SharedDirs). }
  Found := '';
  Best := -1;
  for I := 0 to FFiles.Count - 1 do
  begin
    B := LowerCase(BaseName(FFiles[I].Path));
    if (B = N + '.pas') or (B = N + '.pp') then
    begin
      Shared := SharedDirs(FFiles[I].Path, AFromPath);
      if Shared > Best then
      begin
        Best := Shared;
        Found := FFiles[I].Path;
      end;
    end;
  end;
  if Found <> '' then
  begin
    APath := Found;
    if FEditors.DocOf(APath) <> nil then
    begin
      AText := FEditors.DocOf(APath).Editor.Text;
      Exit(True);
    end;
    try
      AText := FFs.ReadText(APath);
      Exit(True);
    except
      on E: EFileError do
        Result := False;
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
    function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Self.UnitSource(AFrom, AUnit, APath, AText);
    end);
  if not T.Found then
  begin
    if not GoToIndexedDeclaration(D) then
      FStatus.SetField(0, 'Cannot find the declaration');
    Exit;
  end;
  if T.Path = D.Path then
    Text := D.Editor.Text
  else if not SourceText(T.Path, Text) then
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
    function (const AFrom, AUnit: string; out APath, AText: string): Boolean
    begin
      Result := Self.UnitSource(AFrom, AUnit, APath, AText);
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
  if FEditors.Active() = ADoc then
    RefreshProblemsPanel();
end;

procedure THexagramWindow.UpdateToolButtons();
begin
  FProjectButton.Checked := (FSide.Collapsed = scNone) and FProjectPage.Visible;
  FStructureButton.Checked := (FSide.Collapsed = scNone) and FStructurePage.Visible;
  FCommitButton.Checked := CommitVisible();
  FFindButton.Checked := (FWork.Collapsed = scNone) and (FBottom.Current = 0);
  FBuildButton.Checked := (FWork.Collapsed = scNone) and (FBottom.Current = 1);
  FRunButton.Checked := (FWork.Collapsed = scNone) and (FBottom.Current = 2);
  FDebugButton.Checked := (FWork.Collapsed = scNone) and (FBottom.Current = 3);
  FTestsButton.Checked := (FWork.Collapsed = scNone) and (FBottom.Current = 4);
  FProblemsButton.Checked := (FWork.Collapsed = scNone) and (FBottom.Current = 6);
  FGitButton.Checked := (FWork.Collapsed = scNone) and (FBottom.Current = GitPage);
end;

procedure THexagramWindow.ShowSidePage(APage: Int);
begin
  FProjectPage.Visible := APage = 0;
  FStructurePage.Visible := APage = 1;
  FCommitPage.Visible := APage = 2;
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

function THexagramWindow.CommitVisible(): Boolean;
begin
  Result := (FSide.Collapsed = scNone) and FCommitPage.Visible;
end;

procedure THexagramWindow.ToggleCommit();
begin
  if CommitVisible() then
    FSide.Collapsed := scFirst
  else
  begin
    ShowSidePage(2);
    RefreshVcs();
  end;
  UpdateToolButtons();
end;

procedure THexagramWindow.ShowCommit();
begin
  if not CommitVisible() then
  begin
    ShowSidePage(2);
    RefreshVcs();
  end;
  FocusWidget(FCommit.MessageEdit, True);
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

{ The run markers that apply where ADoc is (hx.lang.runmarkers): a
  program's in its application module's main source, the tests' under a
  module's test root; their lines in ALines. }
function THexagramWindow.RunMarkersOf(ADoc: TEditorDoc; ALines: TList<Int>): TList<TRunMarker>;
var
  M: TModule;
  R: TRunMarker;
  Text: string;
begin
  Result := TList<TRunMarker>.Create();
  if (ADoc = nil) or not IsPascalPath(ADoc.Path) then
    Exit;
  M := FProject.FindModule(OwnerOf(FProject, ADoc.Path));
  if M = nil then
    Exit;
  Text := ADoc.Editor.Text;
  for R in RunMarkers(TreeOf(ADoc)) do
    if ((R.Kind = rmProgram) and (M.Kind = mkApplication) and (M.MainSource <> '') and
      (ADoc.Path = JoinPath(M.SourceRoot, M.MainSource))) or
      ((R.Kind <> rmProgram) and (M.TestRoot <> '') and StartsStr(M.TestRoot + '/', ADoc.Path)) then
    begin
      Result.Add(R);
      ALines.Add(PosOfOffset(Text, R.Offset).Line);
    end;
end;

function THexagramWindow.HasRunGlyph(const APath: string; ALine: Int): Boolean;
var
  Lines: TList<Int>;
begin
  Lines := TList<Int>.Create();
  RunMarkersOf(FEditors.DocOf(APath), Lines);
  Result := Lines.IndexOf(ALine) >= 0;
end;

{ A click on a run glyph: Run and Debug for a program (each of its
  module's configurations), Run for a test class or a test. }
procedure THexagramWindow.OfferRun(const APath: string; ALine: Int);
var
  Lines: TList<Int>;
  Markers: TList<TRunMarker>;
  R: TRunMarker;
  M: TModule;
  I: Int;
  Items: TChooserItems;
  It: TChooserItem;
  C: TRunConfig;
begin
  Lines := TList<Int>.Create();
  Markers := RunMarkersOf(FEditors.DocOf(APath), Lines);
  I := Lines.IndexOf(ALine);
  if I < 0 then
    Exit;
  R := Markers[I];
  M := FProject.FindModule(OwnerOf(FProject, APath));
  Items := TChooserItems.Create();
  SetLength(It.Positions, 0);
  It.Detail := '';
  if R.Kind = rmProgram then
  begin
    for C in RunConfigs() do
      if C.Module = M.Name then
      begin
        It.Text := 'Run ''' + C.Name + '''';
        It.Key := 'run:' + C.Name;
        It.Icon := Icon('run');
        Items.Add(It);
        It.Text := 'Debug ''' + C.Name + '''';
        It.Key := 'debug:' + C.Name;
        It.Icon := Icon('debug');
        Items.Add(It);
      end;
  end
  else
  begin
    It.Text := 'Run ''' + R.Name + '''';
    It.Key := 'test:' + M.Name + ':' + R.Name;
    It.Icon := Icon('run');
    Items.Add(It);
  end;
  ShowChooser('Run', '',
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

{ The tests of AModule that AFilter names (a class, or Class.Test). }
procedure THexagramWindow.RunTestsMatching(const AModule, AFilter: string);
var
  M: TModule;
begin
  M := FProject.FindModule(AModule);
  if M = nil then
    Exit;
  FEditors.SaveAll();
  ShowBottom(4);
  FTests.RunMatching(M, AFilter);
end;

{ Breakpoint dots, run glyphs, and the execution point's arrow and line. }
procedure THexagramWindow.RefreshDecorations(const APath: string);
var
  Doc: TEditorDoc;
  Lines: TList<Int>;
  A: TLineDecorations;
  I, N: Int;
  Red, Blue, Green: TColor;
  RunLines: TList<Int>;
begin
  Doc := FEditors.DocOf(APath);
  if Doc = nil then
    Exit;
  Red := TColor.FromHex('#db3b4b');
  Blue := TColor.FromHex('#3574f0');
  Lines := FBreakpoints.Lines(APath);
  RunLines := TList<Int>.Create();
  RunMarkersOf(Doc, RunLines);
  N := Lines.Count + RunLines.Count;
  if (FExecPath = APath) and (FExecLine >= 0) then
    N := N + 1;
  SetLength(A, N);
  if CurrentTheme().Dark then
    Green := TColor.FromHex('#5fb865')
  else
    Green := TColor.FromHex('#208a3c');
  for I := 0 to RunLines.Count - 1 do
    A[Lines.Count + I] := LineDecoration(RunLines[I], ggRun, Green, TColor.FromHex('#00000000'));
  { A conditional breakpoint is amber. }
  for I := 0 to Lines.Count - 1 do
    if FBreakpoints.Condition(APath, Lines[I]) <> '' then
      A[I] := LineDecoration(Lines[I], ggDot, TColor.FromHex('#e5a50a'), TColor.FromHex('#00000000'))
    else
      A[I] := LineDecoration(Lines[I], ggDot, Red, TColor.FromHex('#00000000'));
  { Stopped where the program raised: the line in red. }
  if (FDebug.Session() <> nil) and (FDebug.Session().State = dbsPaused) and
    (FDebug.Session().StopReason = 'exception') then
    Blue := Red;
  if (FExecPath = APath) and (FExecLine >= 0) then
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
  FNotesPath := D.Path;
  { Stopped where the program raised: the exception after the line. }
  if (S.StopReason = 'exception') and (S.StopText <> '') then
    D.Editor.SetLineNote(FExecLine, Shortened(S.StopText));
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
    if (Line = FExecLine) and (S.StopReason = 'exception') and (S.StopText <> '') then
      D.Editor.SetLineNote(Line, Shortened(S.StopText) + '; ' + Notes[Line])
    else
      D.Editor.SetLineNote(Line, Notes[Line]);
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

procedure THexagramWindow.ShowChooser(const ATitle, APlaceholder: string; AProvider: TChooserProvider;
  AFromSelection: Boolean);
var
  C: TChooserPopup;
  Initial: string;
  D: TEditorDoc;
begin
  Initial := '';
  D := FEditors.Active();
  if AFromSelection and (D <> nil) and (Pos(#10, D.Editor.SelectedText()) < 0) then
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
      else if Pos('uses:', AItem.Key) = 0 then
        Self.AddUnitToUsesAtCaret(Copy(AItem.Key, 5, Length(AItem.Key) - 5))
      else if Pos('template:', AItem.Key) = 0 then
        Self.InsertLiveTemplate(Copy(AItem.Key, 9, Length(AItem.Key) - 9))
      else if Pos('surround:', AItem.Key) = 0 then
        Self.SurroundWith(Copy(AItem.Key, 9, Length(AItem.Key) - 9))
      else if Pos('history:', AItem.Key) = 0 then
      begin
        Rest := Copy(AItem.Key, 8, Length(AItem.Key) - 8);
        Colon := Pos(':', Rest);
        Rest := Copy(Rest, Colon + 1, Length(Rest) - Colon - 1);
        if Self.FEditors.Open(Rest) then
          Self.ShowLocalHistory(Rest, StrToIntDef(Copy(AItem.Key, 8, Colon), -1));
      end
      else if Pos('override:', AItem.Key) = 0 then
        Self.OverrideChosen(StrToIntDef(Copy(AItem.Key, 9, Length(AItem.Key) - 9), -1))
      else if Pos('test:', AItem.Key) = 0 then
      begin
        Rest := Copy(AItem.Key, 5, Length(AItem.Key) - 5);
        Colon := Pos(':', Rest);
        Self.RunTestsMatching(Copy(Rest, 0, Colon), Copy(Rest, Colon + 1, Length(Rest) - Colon - 1));
      end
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
  { The Git branch, shown once the project is found in a working tree. }
  FBranchButton := Bar.AddButton('');
  FBranchButton.Icon := Icon('vcs');
  FBranchButton.DropDown := True;
  FBranchButton.Visible := False;
  FBranchButton.Clicked.Connect(procedure [Weak Self] () begin if Self <> nil then Self.ShowBranches(); end);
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
      { A build already running keeps the tool it started with. }
      if Self.FNewBuildTool <> nil then
        Self.FBuildTool := Self.FNewBuildTool(Self.FSettings);
      Self.ApplyAppearance();
      Self.UpdateParameterHints();
      if Self.ApplyCommitHistory() then
        Self.StoreSession();
      { Always: its changes may have been edited. }
      if AKeymapId <> '' then
        Self.UseKeymap(AKeymapId);
    end, FActions,
    function [Weak Self] (const AId: string): string
    begin
      Result := '';
      if Self <> nil then
        Result := Self.KeymapOverrides(AId);
    end, IsMacStyle());
  Result.OnKeymapChanges := procedure [Weak Self] (AChanges: TDictionary<string, string>)
    var
      Id: string;
    begin
      if Self <> nil then
        for Id in AChanges.Keys() do
          Self.SaveKeymapOverrides(Id, AChanges[Id]);
    end;
end;

{ The user's changes to keymap AId, as keymap text: in
  <config>/keymaps/<id>.keymap beside settings.json. }
function THexagramWindow.KeymapOverrides(const AId: string): string;
begin
  if FKeymapChanges.TryGetValue(AId, Result) then
    Exit;
  Result := '';
  if FSettingsPath = '' then
    Exit;
  try
    if FFs.Exists(KeymapOverridesPath(AId)) then
      Result := FFs.ReadText(KeymapOverridesPath(AId));
  except
    on E: EFileError do
      Result := '';
  end;
  FKeymapChanges[AId] := Result;
end;

function THexagramWindow.KeymapOverridesPath(const AId: string): string;
begin
  Result := JoinPath(JoinPath(ParentDir(FSettingsPath), 'keymaps'), AId + '.keymap');
end;

procedure THexagramWindow.SaveKeymapOverrides(const AId, AText: string);
begin
  FKeymapChanges[AId] := AText;
  if FSettingsPath = '' then
    Exit;
  try
    if Trim(AText) = '' then
      FFs.RemoveFile(KeymapOverridesPath(AId))
    else
      FFs.WriteText(KeymapOverridesPath(AId), '# Changes to the keymap ' + AId + ' (Settings > Keymap).' + #10 +
        AText);
  except
    on E: EFileError do
      FStatus.SetField(0, 'Keymap not saved: ' + E.Message);
  end;
end;

{ ------------------------------------------------------------------------
  IDE settings and opening another project
  ------------------------------------------------------------------------ }

procedure THexagramWindow.UseSettings(ASettings: TIdeSettings; const APath: string);
begin
  FSettings := ASettings;
  FSettingsPath := APath;
  { The keymap again, with the changes kept beside the settings. }
  FKeymapChanges.Clear();
  UseKeymap(FKeymapId);
  ApplyAppearance();
  UpdateParameterHints();
  ApplyCommitHistory();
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
  { Status colours are the theme's kind's. }
  for I := 0 to Self.Application.WindowCount() - 1 do
    if Self.Application.Window(I) is THexagramWindow then
      THexagramWindow(Self.Application.Window(I)).ApplyVcs();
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
  Dir, Path: string;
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
  Path := FTree.PathOfRow(ARow);
  if (FVcs <> nil) and (Path <> '') then
  begin
    M.AddSeparator();
    M.Add('Show History', procedure [Weak Self] ()
      begin
        if Self <> nil then
          Self.ShowHistory(Path);
      end);
  end;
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
  { Ctrl+D: in the editor, as here; elsewhere Show Diff. }
  FActions.Add('code.duplicateLine', 'Duplicate Line or Selection', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.EditLines(0);
    end).Applies := function [Weak Self] (): Boolean
    begin
      Result := (Self <> nil) and Self.DocEditorFocused();
    end;
  FActions.Add('code.deleteLine', 'Delete Line', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.EditLines(1);
    end);
  FActions.Add('code.moveLineUp', 'Move Line Up', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.EditLines(2);
    end);
  FActions.Add('code.moveLineDown', 'Move Line Down', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.EditLines(3);
    end);
  FActions.Add('code.moveStatementUp', 'Move Statement Up', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.MoveStatement(True);
    end);
  FActions.Add('code.moveStatementDown', 'Move Statement Down', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.MoveStatement(False);
    end);
  FActions.Add('navigate.nextError', 'Next Highlighted Error', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.GoToProblem(True);
    end);
  FActions.Add('navigate.prevError', 'Previous Highlighted Error', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.GoToProblem(False);
    end);
  FActions.Add('vcs.rollback', 'Rollback Lines', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.RollbackLines();
    end);
  FActions.Add('vcs.nextChange', 'Next Change', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.GoToChange(True);
    end);
  FActions.Add('vcs.prevChange', 'Previous Change', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.GoToChange(False);
    end);
  FActions.Add('vcs.showDiff', 'Show Diff', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowDiff();
    end);
  { F7 and Shift+F7 in a diff; Step Into and Smart Step Into elsewhere. }
  FActions.Add('diff.nextDifference', 'Next Difference', procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.FocusedDiff() <> nil) then Self.FocusedDiff().NextDifference();
    end).Applies := function [Weak Self] (): Boolean
    begin
      Result := (Self <> nil) and (Self.FocusedDiff() <> nil);
    end;
  FActions.Add('diff.prevDifference', 'Previous Difference', procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.FocusedDiff() <> nil) then Self.FocusedDiff().PreviousDifference();
    end).Applies := function [Weak Self] (): Boolean
    begin
      Result := (Self <> nil) and (Self.FocusedDiff() <> nil);
    end;
  FActions.Add('vcs.showHistory', 'Show History', procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.ChosenPath() <> '') then Self.ShowHistory(Self.ChosenPath());
    end);
  FActions.Add('vcs.annotate', 'Annotate with Git Blame', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ToggleAnnotations();
    end);
  FActions.Add('toolwindow.commit', 'Commit Tool Window', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ToggleCommit();
    end);
  FActions.Add('vcs.commit', 'Commit…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowCommit();
    end);
  FActions.Add('vcs.commitAndPush', 'Commit and Push…', procedure [Weak Self] ()
    begin
      if Self = nil then
        Exit;
      Self.ShowCommit();
      if Self.FCommit.CanCommit() then
      begin
        Self.FPushAfterCommit := True;
        Self.DoCommit();
      end;
    end);
  FActions.Add('vcs.branches', 'Branches…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowBranches();
    end);
  FActions.Add('vcs.push', 'Push…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowPush();
    end);
  FActions.Add('vcs.update', 'Update Project', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.DoPull();
    end);
  FActions.Add('vcs.fetch', 'Fetch', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.DoFetch();
    end);
  FActions.Add('vcs.showMessageHistory', 'Commit Message History…', procedure [Weak Self] ()
    begin
      if Self <> nil then
      begin
        Self.ShowCommit();
        Self.FCommit.ShowMessageHistory();
      end;
    end);
  FActions.Add('toolwindow.git', 'Git Tool Window', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ToggleGitLog();
    end);
  FActions.Add('navigate.lastEditLocation', 'Last Edit Location', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.GoToLastEdit();
    end);
  FActions.Add('code.completion', 'Basic Completion', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.StartCompletion(True);
    end);
  FActions.Add('code.smartCompletion', 'Type-Matching Completion', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.StartCompletion(True, True);
    end);
  FActions.Add('code.parameterInfo', 'Parameter Info', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowParameterInfo(True);
    end);
  FActions.Add('code.quickDocumentation', 'Quick Documentation', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowQuickDocumentation();
    end);
  FActions.Add('code.quickDefinition', 'Quick Definition', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowQuickDefinition();
    end);
  FActions.Add('code.generate', 'Generate…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowGenerateMenu();
    end).Applies := function [Weak Self] (): Boolean
    begin
      Result := (Self <> nil) and Self.PascalEditorFocused();
    end;
  FActions.Add('code.overrideMethods', 'Override Methods…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowOverrideMethods();
    end);
  FActions.Add('code.implementMethods', 'Implement Methods…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ImplementMethodsAtCaret();
    end);
  FActions.Add('pascal.classCompletion', 'Class Completion', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ClassCompletionAtCaret();
    end);
  FActions.Add('localHistory.showHistory', 'Show History', procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.FEditors.Active() <> nil) then
        Self.ShowLocalHistory(Self.FEditors.Active().Path);
    end);
  FActions.Add('localHistory.recentChanges', 'Recent Changes', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowRecentChanges();
    end);
  FActions.Add('code.insertLiveTemplate', 'Insert Live Template…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowLiveTemplates(False);
    end);
  FActions.Add('code.surroundWith', 'Surround With…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowLiveTemplates(True);
    end);
  FActions.Add('code.surroundWithLiveTemplate', 'Surround with Live Template…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowLiveTemplates(True);
    end);
  FActions.Add('code.showIntentions', 'Show Context Actions', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowIntentions();
    end);
  FActions.Add('refactor.rename', 'Rename…', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.RenameAtCaret();
    end);
  FActions.Add('toolwindow.problems', 'Problems Tool Window', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ToggleBottom(6);
    end);
  FActions.Add('debug.showExecutionPoint', 'Show Execution Point', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.ShowExecutionPoint();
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
  FActions.Add('code.addCaretNextOccurrence', 'Add Selection for Next Occurrence', procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.FEditors.Active() <> nil) and
        not Self.FEditors.Active().Editor.SelectNextOccurrence() then
        Self.FStatus.SetField(0, 'No more occurrences');
    end);
  FActions.Add('code.unselectOccurrence', 'Unselect Occurrence', procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.FEditors.Active() <> nil) then
        Self.FEditors.Active().Editor.UnselectOccurrence();
    end);
  FActions.Add('code.selectAllOccurrences', 'Select All Occurrences', procedure [Weak Self] ()
    begin
      if (Self <> nil) and (Self.FEditors.Active() <> nil) then
        Self.FEditors.Active().Editor.SelectAllOccurrences();
    end);
  FActions.Add('code.addCaretsToLineEnds', 'Add Carets to Ends of Selected Lines', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.AddCaretsToLineEnds();
    end);
  FActions.Add('editor.cloneCaretAbove', 'Clone Caret Above', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.CloneCaret(-1);
    end);
  FActions.Add('editor.cloneCaretBelow', 'Clone Caret Below', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.CloneCaret(1);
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
  { Applies only to a paused program: F9 (Lazarus, Delphi) and F5 (VS Code)
    resume one, else start debugging. }
  FActions.Add('debug.resume', 'Resume Program', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FDebug.Resume();
    end).Applies := function [Weak Self] (): Boolean
    begin
      Result := (Self <> nil) and (Self.FDebug.Session() <> nil) and (Self.FDebug.Session().State = dbsPaused);
    end;
  FActions.Add('debug.stepOver', 'Step Over', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FDebug.StepOver();
    end);
  FActions.Add('debug.stepInto', 'Step Into', procedure [Weak Self] ()
    begin
      if Self <> nil then Self.FDebug.StepIn();
    end).Applies := function [Weak Self] (): Boolean
    begin
      Result := (Self <> nil) and (Self.FocusedDiff() = nil);
    end;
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
  { Alt+Insert: New, but Generate in a Pascal editor. }
  FActions.Add('project.newFile', 'New…', procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.ShowNewMenu(Self.NewTargetDir(True));
    end).Applies := function [Weak Self] (): Boolean
    begin
      Result := (Self <> nil) and not Self.PascalEditorFocused();
    end;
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
  Sub := M.AddSubMenu('Local History');
  MenuAction(Sub, 'localHistory.showHistory');
  MenuAction(Sub, 'localHistory.recentChanges');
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
  Sub := M.AddSubMenu('Multiple Carets');
  MenuAction(Sub, 'code.addCaretNextOccurrence');
  MenuAction(Sub, 'code.unselectOccurrence');
  MenuAction(Sub, 'code.selectAllOccurrences');
  Sub.AddSeparator();
  MenuAction(Sub, 'code.addCaretsToLineEnds');
  MenuAction(Sub, 'editor.cloneCaretAbove');
  MenuAction(Sub, 'editor.cloneCaretBelow');
  M.AddSeparator();
  MenuAction(M, 'find.inPath');
  MenuAction(M, 'find.usages');
  MenuAction(M, 'find.showUsages');
  M := ABar.AddMenu('&View');
  Sub := M.AddSubMenu('Tool Windows');
  MenuAction(Sub, 'toolwindow.project');
  MenuAction(Sub, 'toolwindow.structure');
  MenuAction(Sub, 'toolwindow.commit');
  MenuAction(Sub, 'toolwindow.find');
  MenuAction(Sub, 'toolwindow.build');
  MenuAction(Sub, 'toolwindow.run');
  MenuAction(Sub, 'toolwindow.debug');
  MenuAction(Sub, 'toolwindow.tests');
  MenuAction(Sub, 'toolwindow.problems');
  MenuAction(Sub, 'toolwindow.git');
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
  MenuAction(M, 'navigate.lastEditLocation');
  MenuAction(M, 'navigate.nextError');
  MenuAction(M, 'navigate.prevError');
  MenuAction(M, 'navigate.selectIn');
  M := ABar.AddMenu('&Code');
  MenuAction(M, 'code.completion');
  MenuAction(M, 'code.smartCompletion');
  MenuAction(M, 'code.parameterInfo');
  MenuAction(M, 'code.quickDocumentation');
  MenuAction(M, 'code.quickDefinition');
  M.AddSeparator();
  MenuAction(M, 'code.generate');
  MenuAction(M, 'code.overrideMethods');
  MenuAction(M, 'code.implementMethods');
  MenuAction(M, 'pascal.classCompletion');
  MenuAction(M, 'code.insertLiveTemplate');
  MenuAction(M, 'code.surroundWith');
  MenuAction(M, 'code.showIntentions');
  M.AddSeparator();
  MenuAction(M, 'code.commentLine');
  MenuAction(M, 'code.commentBlock');
  M.AddSeparator();
  MenuAction(M, 'code.duplicateLine');
  MenuAction(M, 'code.deleteLine');
  MenuAction(M, 'code.moveLineUp');
  MenuAction(M, 'code.moveLineDown');
  MenuAction(M, 'code.moveStatementUp');
  MenuAction(M, 'code.moveStatementDown');
  M.AddSeparator();
  Sub := M.AddSubMenu('Folding');
  MenuAction(Sub, 'code.fold');
  MenuAction(Sub, 'code.unfold');
  MenuAction(Sub, 'code.foldAll');
  MenuAction(Sub, 'code.unfoldAll');
  M := ABar.AddMenu('&Refactor');
  MenuAction(M, 'refactor.rename');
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
  MenuAction(M, 'debug.showExecutionPoint');
  M.AddSeparator();
  MenuAction(M, 'debug.editBreakpoint');
  MenuAction(M, 'debug.newWatch');
  FCatchItem := MenuAction(M, 'debug.stopOnExceptions');
  FCatchItem.Checkable := True;
  FCatchItem.Checked := True;
  M := ABar.AddMenu('&Git');
  MenuAction(M, 'vcs.commit');
  MenuAction(M, 'vcs.commitAndPush');
  MenuAction(M, 'vcs.showMessageHistory');
  MenuAction(M, 'vcs.push');
  MenuAction(M, 'vcs.update');
  MenuAction(M, 'vcs.fetch');
  MenuAction(M, 'vcs.branches');
  M.AddSeparator();
  MenuAction(M, 'vcs.annotate');
  MenuAction(M, 'vcs.showDiff');
  MenuAction(M, 'vcs.showHistory');
  MenuAction(M, 'toolwindow.git');
  M.AddSeparator();
  MenuAction(M, 'vcs.rollback');
  MenuAction(M, 'vcs.nextChange');
  MenuAction(M, 'vcs.prevChange');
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
  K := UserKeymap(AId, KeymapOverrides(AId));
  if K = nil then
  begin
    FKeymapId := BundledKeymapNameFor(IsMacStyle());
    K := UserKeymap(FKeymapId, KeymapOverrides(FKeymapId));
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
  I, L, Kept: Int;
  D: TEditorDoc;
  P: string;
  State: TWindowState;
begin
  S := TSession.Create();
  S.Keymap := FKeymapId;
  S.RunConfig := FLastRun;
  { A comparison's tab is not kept: the active tab is counted among the
    files' tabs. }
  S.Active := -1;
  Kept := 0;
  for I := 0 to FEditors.TabCount() - 1 do
  begin
    if FEditors.TabPath(I) = '' then
      Continue;
    if I = FEditors.ActiveIndex() then
      S.Active := Kept;
    Kept := Kept + 1;
    D := FEditors.Doc(I);
    if D <> nil then
      S.AddFile(D.Path, D.Editor.Caret.Line, D.Editor.Caret.Col)
    else
      S.AddFile(FEditors.TabPath(I), 0, 0);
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
  S.CommitMessageHeight := FCommit.MessageHeight;
  if (FCommitMessages <> nil) and FSettings.CommitMessageHistory then
    S.CommitMessages.AddRange(FCommitMessages);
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
  if S.CommitMessageHeight > 0 then
    FCommit.MessageHeight := S.CommitMessageHeight;
  FCommitMessages := S.CommitMessages;
  ApplyCommitHistory();
  if (S.BottomPage >= 0) and (S.BottomPage < FBottom.TabCount()) then
    ShowBottom(S.BottomPage);
  for I := 0 to S.Files.Count - 1 do
    if FFs.Exists(S.Files[I].Path) then
      FEditors.Open(S.Files[I].Path, S.Files[I].Line, S.Files[I].Col);
  if (S.Active >= 0) and (S.Active < FEditors.TabCount()) then
    FEditors.Tabs.Current := S.Active;
  for I := 0 to FEditors.TabCount() - 1 do
    RefreshDecorations(FEditors.TabPath(I));
  { Saved as they change, so a quit that skips closing keeps them. }
  FDebug.WatchesChanged.Connect(procedure [Weak Self] ()
    begin
      if Self <> nil then Self.StoreSession();
    end);
end;


{ Git (docs/plan.adoc, "Git").  git status and git show run on a worker
  thread (TVcsJob); what they find is applied here, on the UI thread: the
  branch widget, the colours of files in the tree and on the tabs, and the
  change marks of every open editor. }

procedure THexagramWindow.StartVcs(ARunner: IProcessRunner; const AGit: string);
var
  Root: string;
begin
  FVcs := nil;
  FVcsStatus := nil;
  FVcsHeads := TDictionary<string, string>.Create();
  Root := TGitRepository.Discover(ARunner, AGit, FProject.ProjectDir);
  if Root <> '' then
  begin
    FVcs := TGitRepository.Create(ARunner, AGit, Root);
    FVcs.Files := FFs;
    FCommit.ShowNote('');
  end
  else
  begin
    FCommit.SetStatus(nil);
    FCommit.ShowNote('The project is not in a Git working tree');
  end;
  RefreshVcs();
end;

function THexagramWindow.VcsActive(): Boolean;
begin
  Result := FVcs <> nil;
end;

function THexagramWindow.VcsBusy(): Boolean;
begin
  Result := (FVcsJob <> nil) or FVcsAgain or ((FGitJobs <> nil) and (FGitJobs.Count > 0));
end;

procedure THexagramWindow.RefreshVcs();
var
  Paths: TList<string>;
  I: Int;
begin
  if FVcs = nil then
    Exit;
  if FVcsJob <> nil then
  begin
    FVcsAgain := True;
    Exit;
  end;
  FVcsAgain := False;
  Paths := TList<string>.Create();
  for I := 0 to FEditors.TabCount() - 1 do
    if FEditors.TabPath(I) <> '' then
      Paths.Add(FEditors.TabPath(I));
  FVcsJob := TVcsJob.Create(FVcs, Paths, Backend(),
    procedure [Weak Self] (ASnapshot: TVcsSnapshot)
    begin
      if Self <> nil then
        Self.VcsDone(ASnapshot);
    end);
end;

procedure THexagramWindow.VcsDone(ASnapshot: TVcsSnapshot);
var
  Moved: Boolean;
begin
  if FVcsJob = nil then
    Exit;
  FVcsJob.WaitFor();
  FVcsJob := nil;
  { git failed (the working tree went away): keep what was shown. }
  if ASnapshot.Status <> nil then
  begin
    Moved := (FVcsStatus <> nil) and (FVcsStatus.Branch.Oid <> ASnapshot.Status.Branch.Oid);
    FVcsStatus := ASnapshot.Status;
    FVcsHeads := ASnapshot.Heads;
    ApplyVcs();
    { HEAD moved (a commit, a checkout): blame and read the log again. }
    if Moved then
    begin
      Reannotate();
      RefreshChangeDiffs();
      if FGitLog.HasCommits then
        LoadLog();
    end;
  end;
  if FVcsAgain then
    RefreshVcs();
end;

function THexagramWindow.VcsColorOf(const APath: string): TColor;
var
  Rel: string;
begin
  Result := TColor.FromHex('#00000000');
  if (FVcs = nil) or (FVcsStatus = nil) then
    Exit;
  Rel := FVcs.RelativePath(APath);
  if Rel <> '' then
    Result := VcsStateColor(FVcsStatus.StateOf(Rel), CurrentTheme().Dark);
end;

procedure THexagramWindow.ApplyVcs();
var
  I: Int;
begin
  if (FVcs = nil) or (FVcsStatus = nil) then
    Exit;
  FBranchButton.Text := BranchText(FVcsStatus);
  FBranchButton.Tooltip := BranchTooltip(FVcsStatus);
  FBranchButton.Visible := True;
  FCommit.SetStatus(FVcsStatus);
  FTree.Recolor();
  for I := 0 to FEditors.TabCount() - 1 do
  begin
    FEditors.Tabs.SetTabColor(I, VcsColorOf(FEditors.TabPath(I)));
    UpdateChangeMarks(FEditors.TabPath(I));
  end;
end;

{ APath's changed lines against HEAD; none for a file HEAD does not have
  (a new file is coloured, not marked line by line). }
procedure THexagramWindow.UpdateChangeMarks(const APath: string);
var
  D: TEditorDoc;
  Head: string;
  Changes: TList<TLineChange>;
begin
  D := FEditors.DocOf(APath);
  if D = nil then
    Exit;
  if FVcsChanges = nil then
    FVcsChanges := TDictionary<string, TList<TLineChange>>.Create();
  if (FVcsHeads = nil) or not FVcsHeads.TryGetValue(APath, Head) then
  begin
    FVcsChanges.Remove(APath);
    D.Editor.ClearChangeMarks();
    ApplyAnnotations(APath);
    Exit;
  end;
  Changes := LineChanges(Head, D.Editor.Text);
  FVcsChanges[APath] := Changes;
  D.Editor.SetChangeMarks(ChangeMarksOf(Changes, CurrentTheme().Dark));
  ApplyAnnotations(APath);
end;

function THexagramWindow.ChangesOf(const APath: string): TList<TLineChange>;
begin
  if (FVcsChanges = nil) or not FVcsChanges.TryGetValue(APath, Result) then
    Result := TList<TLineChange>.Create();
end;

function THexagramWindow.ChangePopup(): TChangePopup;
begin
  Result := nil;
  if (FChangePopup <> nil) and FChangePopup.IsOpen() then
    Result := FChangePopup;
end;

procedure THexagramWindow.CloseChangePopup();
begin
  if ChangePopup() <> nil then
    FChangePopup.Close();
  FChangePopup := nil;
end;

{ The popup for change AIndex of APath, under its last line (under the
  line before a deletion's wedge), as IntelliJ IDEA shows it. }
procedure THexagramWindow.ShowChangePopup(const APath: string; AIndex: Int);
var
  D: TEditorDoc;
  Changes: TList<TLineChange>;
  C: TLineChange;
  Head: string;
  Below: Int;
begin
  CloseChangePopup();
  D := FEditors.DocOf(APath);
  Changes := ChangesOf(APath);
  if (D = nil) or (AIndex < 0) or (AIndex >= Changes.Count) or not FVcsHeads.TryGetValue(APath, Head) then
    Exit;
  C := Changes[AIndex];
  Below := C.Line + C.Count - 1;
  if Below < 0 then
    Below := 0;
  FChangePopup := TChangePopup.Create(APath, BaseText(Head, C), C, CurrentTheme().Dark,
    procedure [Weak Self] (ACommand: TChangeCommand)
    begin
      if Self <> nil then
        Self.ChangeCommand(APath, ACommand);
    end);
  ShowPopup(FChangePopup, AnchorAt(D, OffsetOfPos(D.Editor, CodePos(Below, 0))), plBelow);
end;

procedure THexagramWindow.ChangeCommand(const APath: string; ACommand: TChangeCommand);
var
  Changes: TList<TLineChange>;
  K: Int;
begin
  if ChangePopup() = nil then
    Exit;
  Changes := ChangesOf(APath);
  K := ChangeAtLine(Changes, FChangePopup.Change.Line);
  case ACommand of
    ccRollback:
      begin
        CloseChangePopup();
        RollbackChange(APath, K);
      end;
    ccNext, ccPrevious:
      GoToChange(ACommand = ccNext);
  end;
end;

{ The caret to the next (previous) change in the active editor, wrapping
  round, with its popup. }
procedure THexagramWindow.GoToChange(ANext: Boolean);
var
  D: TEditorDoc;
  Changes: TList<TLineChange>;
  Line, K: Int;
begin
  D := FEditors.Active();
  if D = nil then
    Exit;
  Changes := ChangesOf(D.Path);
  Line := D.Editor.Caret.Line;
  { From the popup's change, when one is open. }
  if ChangePopup() <> nil then
    Line := FChangePopup.Change.Line;
  if ANext then
    K := NextChange(Changes, Line)
  else
    K := PreviousChange(Changes, Line);
  if K < 0 then
  begin
    FStatus.SetField(0, 'No changes against HEAD');
    Exit;
  end;
  D.Editor.SetCaret(Changes[K].Line, 0);
  ShowChangePopup(D.Path, K);
end;

{ Change AIndex of APath back to HEAD's lines, as one undoable edit. }
procedure THexagramWindow.RollbackChange(const APath: string; AIndex: Int);
var
  D: TEditorDoc;
  Changes: TList<TLineChange>;
  Head, Text: string;
  E: TTextEdit;
  A, B: TCodePos;
begin
  D := FEditors.DocOf(APath);
  Changes := ChangesOf(APath);
  if (D = nil) or D.ReadOnly or (AIndex < 0) or (AIndex >= Changes.Count) or
    not FVcsHeads.TryGetValue(APath, Head) then
    Exit;
  Text := D.Editor.Text;
  E := RollbackEdit(Text, Head, Changes[AIndex]);
  A := PosOfOffset(Text, E.Start);
  B := PosOfOffset(Text, E.Stop);
  D.Editor.SetSelection(A, B);
  D.Editor.ReplaceSelection(E.Text);
  D.Editor.SetCaret(A.Line, 0);
end;

{ Git > Rollback Lines: the change at the caret's line. }
procedure THexagramWindow.RollbackLines();
var
  D: TEditorDoc;
begin
  D := FEditors.Active();
  if D = nil then
    Exit;
  RollbackChange(D.Path, ChangeAtLine(ChangesOf(D.Path), D.Editor.Caret.Line));
end;


{ git blame, log and diff on a worker thread (TGitJob); ADone gets the
  result on the UI thread, nil when the work raised. }
procedure THexagramWindow.RunGit(AWork: TGitWork; ADone: TGitResultProc);
var
  J: TGitJob;
begin
  if FGitJobs = nil then
    FGitJobs := TList<TThread>.Create();
  J := TGitJob.Create(AWork, Backend(),
    procedure [Weak Self] (AJob: TThread; AResult: TObject)
    begin
      if (Self = nil) or (Self.FGitJobs = nil) or (Self.FGitJobs.IndexOf(AJob) < 0) then
        Exit;
      Self.FGitJobs.Delete(Self.FGitJobs.IndexOf(AJob));
      AJob.WaitFor();
      ADone(AResult);
    end);
  FGitJobs.Add(J);
end;

{ Annotate with Git Blame (docs/plan.adoc, "Git"): on, the active file's
  lines get their commit's date and author in the gutter; off again. }
function THexagramWindow.FocusedDiff(): TDiffViewer;
var
  W: TWidget;
begin
  W := Focus;
  while W <> nil do
  begin
    if W is TDiffViewer then
      Exit(TDiffViewer(W));
    W := W.Parent;
  end;
  Result := nil;
end;

function THexagramWindow.DocEditorFocused(): Boolean;
var
  D: TEditorDoc;
begin
  D := FEditors.Active();
  Result := (D <> nil) and D.Editor.HasFocus();
end;

procedure THexagramWindow.ShowCommitDiff(const ARelPath: string);
var
  C: TCommit;
  Parent, OldText, NewText, OldTitle: string;
  HasOld, HasNew: Boolean;
begin
  C := FGitLog.Selected();
  if (FVcs = nil) or (C = nil) then
    Exit;
  Parent := '';
  if C.Parents.Count > 0 then
    Parent := C.Parents[0];
  OldText := '';
  HasOld := (Parent <> '') and FVcs.FileAt(Parent, ARelPath, OldText);
  HasNew := FVcs.FileAt(C.Hash, ARelPath, NewText);
  if not HasOld and not HasNew then
  begin
    FStatus.SetField(0, ARelPath + ' could not be read from Git');
    Exit;
  end;
  if Parent <> '' then
    OldTitle := Copy(Parent, 0, 8)
  else
    OldTitle := '';
  FEditors.OpenDiff(C.Hash + ':' + ARelPath, BaseName(ARelPath) + ' (' + C.ShortHash() + ')',
    FVcs.AbsolutePath(ARelPath), OldTitle, OldText, C.ShortHash(), NewText);
end;

function THexagramWindow.ChosenPath(): string;
begin
  Result := '';
  if FTree.HasFocus() then
    Result := FTree.PathOfRow(FTree.CurrentRow())
  else if FEditors.Active() <> nil then
    Result := FEditors.Active().Path;
end;

procedure THexagramWindow.ShowDiff();
var
  D: TEditorDoc;
  Path, Rel, Head, Current: string;
begin
  Path := ChosenPath();
  if Path = '' then
    Exit;
  if FVcs = nil then
  begin
    FStatus.SetField(0, 'The project is not in a Git working tree');
    Exit;
  end;
  Rel := FVcs.RelativePath(Path);
  if (Rel = '') or not FVcs.FileAt('HEAD', Rel, Head) then
  begin
    FStatus.SetField(0, BaseName(Path) + ' is not in HEAD');
    Exit;
  end;
  D := FEditors.DocOf(Path);
  if D <> nil then
    Current := D.Editor.Text
  else
  begin
    try
      Current := FFs.ReadText(Path);
    except
      on E: EFileError do
      begin
        FStatus.SetField(0, BaseName(Path) + ' cannot be read');
        Exit;
      end;
    end;
  end;
  FEditors.OpenDiff('HEAD:' + Path, BaseName(Path) + ' (HEAD)', Path, 'HEAD', Head, 'Your version', Current);
end;

procedure THexagramWindow.ToggleAnnotations();
var
  D: TEditorDoc;
begin
  D := FEditors.Active();
  if D = nil then
    Exit;
  if FVcs = nil then
  begin
    FStatus.SetField(0, 'The project is not in a Git working tree');
    Exit;
  end;
  if FBlames = nil then
    FBlames := TDictionary<string, TBlameResult>.Create();
  if FBlames.ContainsKey(D.Path) then
  begin
    FBlames.Remove(D.Path);
    CloseBlamePopup();
    D.Editor.ClearAnnotations();
    Exit;
  end;
  Annotate(D.Path);
end;

{ Read APath's blame on a worker thread, then show it. }
procedure THexagramWindow.Annotate(const APath: string);
var
  Repo: TGitRepository;
  Path, Rel: string;
begin
  Rel := FVcs.RelativePath(APath);
  if Rel = '' then
  begin
    FStatus.SetField(0, BaseName(APath) + ' is not in the Git working tree');
    Exit;
  end;
  Repo := FVcs;
  Path := APath;
  { Marked at once, so a second toggle while git runs turns it off. }
  FBlames[Path] := nil;
  FStatus.SetField(0, 'Annotating ' + BaseName(Path) + '…');
  RunGit(function [Weak Self] (): TObject
    begin
      Result := BlameFile(Repo, Rel);
    end,
    procedure [Weak Self] (AResult: TObject)
    begin
      if Self <> nil then
        Self.AnnotationsDone(Path, TBlameResult(AResult));
    end);
end;

procedure THexagramWindow.AnnotationsDone(const APath: string; AResult: TBlameResult);
begin
  { Turned off while git ran. }
  if (FBlames = nil) or not FBlames.ContainsKey(APath) then
    Exit;
  if (AResult = nil) or (AResult.Error <> '') then
  begin
    FBlames.Remove(APath);
    if AResult = nil then
      FStatus.SetField(0, 'Cannot annotate ' + BaseName(APath))
    else
      FStatus.SetField(0, 'Cannot annotate ' + BaseName(APath) + ': ' + AResult.Error);
    Exit;
  end;
  FBlames[APath] := AResult;
  FStatus.SetField(0, '');
  ApplyAnnotations(APath);
end;

function THexagramWindow.Annotated(const APath: string): Boolean;
begin
  Result := (FBlames <> nil) and FBlames.ContainsKey(APath);
end;

{ APath's annotations against its editor's lines: the blame is of HEAD's
  text, and a line changed since has none (BaseLines). }
procedure THexagramWindow.ApplyAnnotations(const APath: string);
var
  D: TEditorDoc;
  R: TBlameResult;
begin
  if (FBlames = nil) or not FBlames.TryGetValue(APath, R) or (R = nil) then
    Exit;
  D := FEditors.DocOf(APath);
  if D = nil then
  begin
    FBlames.Remove(APath);
    Exit;
  end;
  D.Editor.SetAnnotations(BlameAnnotations(R, BaseLines(ChangesOf(APath), D.Editor.LineCount())));
end;

{ HEAD moved: blame every annotated file again. }
procedure THexagramWindow.Reannotate();
var
  Paths: TList<string>;
  P: string;
begin
  if (FBlames = nil) or (FBlames.Count = 0) then
    Exit;
  Paths := TList<string>.Create();
  for P in FBlames.Keys() do
    Paths.Add(P);
  for P in Paths do
  begin
    FBlames.Remove(P);
    if FEditors.DocOf(P) <> nil then
      Annotate(P);
  end;
end;

{ The commit of line ALine of APath's editor; nil when it has none. }
function THexagramWindow.BlameCommitAt(const APath: string; ALine: Int): TBlameCommit;
var
  D: TEditorDoc;
  R: TBlameResult;
  Map: TLineMap;
begin
  Result := nil;
  D := FEditors.DocOf(APath);
  if (D = nil) or (FBlames = nil) or not FBlames.TryGetValue(APath, R) or (R = nil) then
    Exit;
  Map := BaseLines(ChangesOf(APath), D.Editor.LineCount());
  if (ALine < 0) or (ALine >= Length(Map)) then
    Exit;
  Result := R.CommitOf(Map[ALine]);
  if (Result <> nil) and Result.Uncommitted() then
    Result := nil;
end;

{ Over an annotation a moment, its popup; from one annotation to
  another, the other's at once.  Off them, the popup stays while the
  pointer is over it (CheckBlamePopup). }
procedure THexagramWindow.AnnotationHovered(const APath: string; ALine: Int);
begin
  FHoverPath := APath;
  FHoverLine := ALine;
  if FBlameShowPending then
  begin
    Backend().StopTimer(FBlameShowTimer);
    FBlameShowPending := False;
  end;
  if ALine < 0 then
    Exit;
  if BlamePopup() <> nil then
  begin
    if (FBlamePopupPath <> APath) or (FBlamePopup.Line <> ALine) then
      ShowBlamePopup(APath, ALine);
    Exit;
  end;
  FBlameShowPending := True;
  FBlameShowTimer := Backend().StartTimer(500, procedure [Weak Self] ()
    begin
      if Self = nil then
        Exit;
      Self.FBlameShowPending := False;
      if (Self.FHoverPath = APath) and (Self.FHoverLine = ALine) then
        Self.ShowBlamePopup(APath, ALine);
    end);
end;

function THexagramWindow.BlamePopup(): TBlamePopup;
begin
  Result := nil;
  if (FBlamePopup <> nil) and FBlamePopup.IsOpen() then
    Result := FBlamePopup;
end;

procedure THexagramWindow.CloseBlamePopup();
begin
  if FBlameChecking then
  begin
    Backend().StopTimer(FBlameCheckTimer);
    FBlameChecking := False;
  end;
  if BlamePopup() <> nil then
    FBlamePopup.Close();
  FBlamePopup := nil;
end;

{ The popup for line ALine's commit, under its annotation. }
procedure THexagramWindow.ShowBlamePopup(const APath: string; ALine: Int);
var
  D: TEditorDoc;
  R: TBlameResult;
  C: TBlameCommit;
  A, WB: TRectF;
begin
  CloseBlamePopup();
  C := BlameCommitAt(APath, ALine);
  D := FEditors.DocOf(APath);
  if (C = nil) or (D = nil) or not FBlames.TryGetValue(APath, R) then
    Exit;
  FBlamePopup := TBlamePopup.Create(C, R.Details(C.Hash), ALine);
  FBlamePopupPath := APath;
  FBlamePopup.HashClicked.Connect(procedure [Weak Self] (AHash: string)
    begin
      if Self <> nil then
      begin
        Self.CloseBlamePopup();
        Self.ShowCommitInLog(AHash);
      end;
    end);
  WB := D.Editor.WindowBounds();
  A := D.Editor.AnnotationRect(ALine);
  ShowPopup(FBlamePopup, RectF(WB.Left + A.Left + 8, WB.Top + A.Top, A.Width - 8, A.Height), plBelow);
  FBlameChecking := True;
  FBlameCheckTimer := Backend().StartTimer(200, procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.CheckBlamePopup();
    end, True);
end;

{ The popup goes once the pointer is over neither it nor its
  annotation. }
procedure THexagramWindow.CheckBlamePopup();
var
  W: TWidget;
begin
  if BlamePopup() = nil then
  begin
    CloseBlamePopup();
    Exit;
  end;
  if (FHoverPath = FBlamePopupPath) and (FHoverLine = FBlamePopup.Line) then
    Exit;
  W := HoverWidget();
  while W <> nil do
  begin
    if W = FBlamePopup then
      Exit;
    W := W.Parent;
  end;
  CloseBlamePopup();
end;

{ The Commit tool window (docs/plan.adoc, "Git"): the ticked files are
  committed as they are on disk, the editors saved first, on a worker
  thread (hooks may take a while); HEAD moves, so the status, blame and
  the log are read again. }

{ The files of APaths with some changes left out: each one's text to
  commit (HEAD's with the changes chosen), taken out of APaths.  The
  editors have been saved, so the disk has the text. }
function THexagramWindow.PartialTexts(APaths: TList<string>): TDictionary<string, string>;
var
  P, HeadRel, Head, Current, Text: string;
  Excl, Whole: TList<string>;
begin
  Result := TDictionary<string, string>.Create();
  Whole := TList<string>.Create();
  for P in APaths do
  begin
    Excl := FCommit.Excluded(P);
    if Excl.Count > 0 then
    begin
      HeadRel := P;
      if (FVcsStatus <> nil) and (FVcsStatus.OriginalPath(P) <> '') then
        HeadRel := FVcsStatus.OriginalPath(P);
      if not FVcs.FileAt('HEAD', HeadRel, Head) then
        Head := '';
      try
        Current := FFs.ReadText(FVcs.AbsolutePath(P));
        Text := PartialText(Head, Current, Excl);
        if Text <> Current then
        begin
          Result[P] := Text;
          Continue;
        end;
      except
        on E: EFileError do ;
      end;
    end;
    Whole.Add(P);
  end;
  APaths.Clear();
  APaths.AddRange(Whole);
end;

procedure THexagramWindow.DoCommit();
var
  Repo: TGitRepository;
  Msg: string;
  Paths: TList<string>;
  Partial: TDictionary<string, string>;
  Amend: Boolean;
begin
  if (FVcs = nil) or FCommitting or not FCommit.CanCommit() then
    Exit;
  FEditors.SaveAll();
  Repo := FVcs;
  Msg := FCommit.Message();
  Paths := FCommit.CheckedPaths();
  Partial := PartialTexts(Paths);
  Amend := FCommit.Amend();
  FCommitting := True;
  FCommit.SetBusy(True);
  FCommit.ShowNote('');
  FStatus.SetField(0, 'Committing…');
  RunGit(function [Weak Self] (): TObject
    begin
      Result := CommitChanges(Repo, Msg, Paths, Amend, Partial);
    end,
    procedure [Weak Self] (AResult: TObject)
    begin
      if Self <> nil then
        Self.CommitDone(TCommitResult(AResult));
    end);
end;

procedure THexagramWindow.CommitDone(AResult: TCommitResult);
var
  ThenPush: Boolean;
begin
  ThenPush := FPushAfterCommit;
  FPushAfterCommit := False;
  FCommitting := False;
  FCommit.SetBusy(False);
  if (AResult = nil) or (AResult.Error <> '') then
  begin
    if AResult = nil then
      FCommit.ShowNote('git commit failed')
    else
      FCommit.ShowNote(AResult.Error);
    FStatus.SetField(0, 'Commit failed');
  end
  else
  begin
    FCommit.Committed();
    RetickChangeDiffs();
    FStatus.SetField(0, CommittedText(AResult));
    if FSettings.CommitMessageHistory then
    begin
      RememberMessage(FCommitMessages, AResult.Message, MaxCommitMessages);
      FCommit.SetMessageHistory(FCommitMessages);
      StoreSession();
    end;
    if ThenPush then
      ShowPush();
  end;
  RefreshVcs();
end;

{ Push, pull and fetch (docs/plan.adoc, "Git"): git talks to the remote
  on a worker thread; the outcome goes in the status bar, and git's words
  in a dialog when it fails. }

function THexagramWindow.ShowPush(): TPushDialog;
var
  Branch: TVcsBranch;
  Remote, Target: string;
  New: Boolean;
  Commits: TList<TCommit>;
begin
  Result := nil;
  if (FVcs = nil) or (FVcsStatus = nil) or FRemoteBusy then
    Exit;
  Branch := FVcsStatus.Branch;
  try
    if Branch.Detached or (Branch.Head = '') then
      raise EVcsError.Create('HEAD is detached: check out a branch to push it');
    if not FVcs.PushTarget(Branch, Remote, Target, New) then
      raise EVcsError.Create('No remote to push to');
    Commits := FVcs.Outgoing(Branch, 100);
  except
    on E: EVcsError do
    begin
      ShowGitError('Push', E.Message);
      Exit;
    end;
  end;
  Result := TPushDialog.Create(Branch.Head, Remote, Target, New, Commits);
  Result.OnPush := procedure [Weak Self] (AForce: Boolean)
    begin
      if Self <> nil then
        Self.DoPush(AForce);
    end;
  Result.ShowIn(Self);
end;

procedure THexagramWindow.DoPush(AForce: Boolean);
var
  Repo: TGitRepository;
  Branch: TVcsBranch;
  Remote, Target, Where: string;
  New: Boolean;
  Count: Int;
begin
  if (FVcs = nil) or (FVcsStatus = nil) or FRemoteBusy then
    Exit;
  Repo := FVcs;
  Branch := FVcsStatus.Branch;
  Where := '';
  Count := 0;
  try
    if FVcs.PushTarget(Branch, Remote, Target, New) then
      Where := Remote + '/' + Target;
    Count := FVcs.Outgoing(Branch, 100).Count;
  except
    on E: EVcsError do ;
  end;
  FRemoteBusy := True;
  FStatus.SetField(0, 'Pushing…');
  RunGit(function [Weak Self] (): TObject
    begin
      Result := PushChanges(Repo, Branch, AForce, Where, Count);
    end,
    procedure [Weak Self] (AResult: TObject)
    begin
      if Self <> nil then
        Self.RemoteDone(TGitOutcome(AResult), 'Push');
    end);
end;

procedure THexagramWindow.DoFetch();
var
  Repo: TGitRepository;
begin
  if (FVcs = nil) or FRemoteBusy then
    Exit;
  Repo := FVcs;
  FRemoteBusy := True;
  FStatus.SetField(0, 'Fetching…');
  RunGit(function [Weak Self] (): TObject
    begin
      Result := FetchChanges(Repo);
    end,
    procedure [Weak Self] (AResult: TObject)
    begin
      if Self <> nil then
        Self.RemoteDone(TGitOutcome(AResult), 'Fetch');
    end);
end;

{ Update Project: the editors saved first, as IntelliJ IDEA does, so git
  sees them; what git writes then shows in them. }
procedure THexagramWindow.DoPull();
var
  Repo: TGitRepository;
begin
  if (FVcs = nil) or FRemoteBusy then
    Exit;
  FEditors.SaveAll();
  Repo := FVcs;
  FRemoteBusy := True;
  FStatus.SetField(0, 'Updating the project…');
  RunGit(function [Weak Self] (): TObject
    begin
      Result := PullChanges(Repo);
    end,
    procedure [Weak Self] (AResult: TObject)
    begin
      if Self <> nil then
        Self.RemoteDone(TGitOutcome(AResult), 'Update Project');
    end);
end;

procedure THexagramWindow.RemoteDone(AResult: TGitOutcome; const ATitle: string);
var
  I: Int;
begin
  FRemoteBusy := False;
  { The editors first: their reload sets the status bar's breadcrumb. }
  if (ATitle = 'Update Project') or (ATitle = 'Checkout') then
    for I := 0 to FEditors.TabCount() - 1 do
      if (FEditors.Doc(I) <> nil) and not FEditors.Doc(I).Modified then
        FEditors.ReloadFromDisk(FEditors.TabPath(I));
  if (AResult = nil) or (AResult.Error <> '') then
  begin
    FStatus.SetField(0, ATitle + ' failed');
    if AResult = nil then
      ShowGitError(ATitle, 'git failed')
    else
      ShowGitError(ATitle, AResult.Error);
  end
  else
    FStatus.SetField(0, AResult.Text);
  { The remote branches moved: the log shows them. }
  if FGitLog.HasCommits and not FLogLoading then
    LoadLog();
  RefreshVcs();
end;

{ The branches popup, as IntelliJ IDEA's: Update, Commit and Push; New
  Branch…; the local branches, the current one ticked, each with its
  actions; the remote branches. }
function THexagramWindow.ShowBranches(): TMenuPopup;
var
  M, Sub, Remotes: TMenu;
  L: TList<TGitBranch>;
  B: TGitBranch;
  It: TMenuItem;
begin
  Result := nil;
  if FVcs = nil then
    Exit;
  try
    L := FVcs.Branches();
  except
    on E: EVcsError do
    begin
      ShowGitError('Branches', E.Message);
      Exit;
    end;
  end;
  M := TMenu.Create('Branches');
  MenuAction(M, 'vcs.update');
  MenuAction(M, 'vcs.commit');
  MenuAction(M, 'vcs.push');
  M.AddSeparator();
  M.Add('New Branch…', NewBranchAction('HEAD'));
  M.AddSeparator();
  Remotes := nil;
  for B in L do
    if not B.Remote then
    begin
      Sub := M.AddSubMenu(B.Name);
      It := M.Item(M.Count() - 1);
      It.Checkable := True;
      It.Checked := B.Current;
      if not B.Current then
        Sub.Add('Checkout', BranchAction(B.Name, False));
      Sub.Add('New Branch from ''' + B.Name + '''…', NewBranchAction(B.Name));
      Sub.Add('Rename…', RenameBranchAction(B.Name));
      if not B.Current then
        Sub.Add('Delete', DeleteBranchAction(B.Name));
    end
    else
    begin
      if Remotes = nil then
        Remotes := M.AddSubMenu('Remote Branches');
      Sub := Remotes.AddSubMenu(B.Name);
      Sub.Add('Checkout', BranchAction(B.Name, True));
      Sub.Add('New Branch from ''' + B.Name + '''…', NewBranchAction(B.Name));
    end;
  if FBranchButton.Visible then
    Result := ShowDropDownMenu(FBranchButton, M)
  else
    Result := ShowDropDownMenu(FProjectSwitch, M);
end;

function THexagramWindow.BranchAction(const AName: string; ARemote: Boolean): TProc;
begin
  Result := procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.CheckoutBranchNamed(AName, ARemote);
    end;
end;

{ Checkout: a local branch is switched to; a remote one gets a local
  branch tracking it, or, when one of its name is there, that one. }
procedure THexagramWindow.CheckoutBranchNamed(const AName: string; ARemote: Boolean);
var
  Repo: TGitRepository;
  Name, Local: string;
  Remote: Boolean;
  B: TGitBranch;
  Slash: Int;
begin
  if FVcs = nil then
    Exit;
  Repo := FVcs;
  Name := AName;
  Remote := ARemote;
  if Remote then
  begin
    Slash := Pos('/', AName);
    Local := Copy(AName, Slash + 1, Length(AName) - Slash - 1);
    try
      for B in Repo.Branches() do
        if not B.Remote and (B.Name = Local) then
        begin
          Name := Local;
          Remote := False;
        end;
    except
      on E: EVcsError do ;
    end;
  end;
  SwitchBranch(function (): TObject
    begin
      Result := CheckoutBranch(Repo, Name, Remote);
    end);
end;

function THexagramWindow.NewBranchAction(const AFrom: string): TProc;
begin
  Result := procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.AskNewBranch(AFrom);
    end;
end;

procedure THexagramWindow.AskNewBranch(const AFrom: string);
var
  Dlg: TBranchNameDialog;
  Title: string;
begin
  if FVcs = nil then
    Exit;
  if AFrom = 'HEAD' then
    Title := 'New Branch'
  else
    Title := 'New Branch from ' + AFrom;
  Dlg := TBranchNameDialog.Create(Title, '', True);
  Dlg.OnName := procedure [Weak Self] (const AName: string; ACheckout: Boolean)
    begin
      if Self <> nil then
        Self.StartNewBranch(AName, AFrom, ACheckout);
    end;
  Dlg.ShowIn(Self);
end;

procedure THexagramWindow.StartNewBranch(const AName, AFrom: string; ACheckout: Boolean);
var
  Repo: TGitRepository;
begin
  if FVcs = nil then
    Exit;
  Repo := FVcs;
  SwitchBranch(function (): TObject
    begin
      Result := MakeBranch(Repo, AName, AFrom, ACheckout);
    end);
end;

function THexagramWindow.RenameBranchAction(const AName: string): TProc;
begin
  Result := procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.AskRenameBranch(AName);
    end;
end;

procedure THexagramWindow.AskRenameBranch(const AName: string);
var
  Dlg: TBranchNameDialog;
begin
  if FVcs = nil then
    Exit;
  Dlg := TBranchNameDialog.Create('Rename ' + AName, AName, False);
  Dlg.OnName := procedure [Weak Self] (const ANew: string; ACheckout: Boolean)
    begin
      if Self <> nil then
        Self.RenameBranch(AName, ANew);
    end;
  Dlg.ShowIn(Self);
end;

procedure THexagramWindow.RenameBranch(const AOld, ANew: string);
begin
  if (FVcs = nil) or (ANew = AOld) then
    Exit;
  try
    FVcs.RenameBranch(AOld, ANew);
    FStatus.SetField(0, 'Renamed ' + AOld + ' to ' + ANew);
  except
    on E: EVcsError do
      ShowGitError('Rename Branch', E.Message);
  end;
  RefreshVcs();
end;

function THexagramWindow.DeleteBranchAction(const AName: string): TProc;
begin
  Result := procedure [Weak Self] ()
    begin
      if Self <> nil then
        Self.DeleteBranch(AName, False);
    end;
end;

{ git branch --delete refuses a branch not merged: asked again, it is
  deleted anyway. }
procedure THexagramWindow.DeleteBranch(const AName: string; AForce: Boolean);
var
  Dlg: TDialog;
  L: TLabel;
begin
  if FVcs = nil then
    Exit;
  try
    FVcs.DeleteBranch(AName, AForce);
    FStatus.SetField(0, 'Deleted branch ' + AName);
  except
    on E: EVcsError do
    begin
      if AForce or (Pos('not fully merged', E.Message) < 0) then
        ShowGitError('Delete Branch', E.Message)
      else
      begin
        Dlg := TDialog.Create('Delete Branch');
        L := TLabel.Create(Dlg.Content(), 'Branch ' + AName + ' is not fully merged: its commits are on no ' +
          'other branch.  Delete it anyway?');
        L.Layout.HAlign := alStart;
        L.WrapWidth := 440;
        L.WordWrap := True;
        Dlg.AddButton('Cancel', drCancel);
        Dlg.AddButton('Delete Anyway', drYes, True);
        Dlg.OnResult := procedure [Weak Self] (AResult: TDialogResult)
          begin
            if (Self <> nil) and (AResult = drYes) then
              Self.DeleteBranch(AName, True);
          end;
        Dlg.ShowIn(Self);
      end;
    end;
  end;
  RefreshVcs();
end;

procedure THexagramWindow.SwitchBranch(AWork: TGitWork);
begin
  if (FVcs = nil) or FRemoteBusy then
    Exit;
  FEditors.SaveAll();
  FRemoteBusy := True;
  FStatus.SetField(0, 'Checking out…');
  RunGit(AWork,
    procedure [Weak Self] (AResult: TObject)
    begin
      if Self <> nil then
        Self.RemoteDone(TGitOutcome(AResult), 'Checkout');
    end);
end;

procedure THexagramWindow.ShowGitError(const ATitle, AMessage: string);
var
  Dlg: TDialog;
  L: TLabel;
begin
  Dlg := TDialog.Create(ATitle + ' Failed');
  L := TLabel.Create(Dlg.Content(), AMessage);
  L.Layout.HAlign := alStart;
  L.WrapWidth := 520;
  L.WordWrap := True;
  Dlg.AddButton('OK', drOK, True);
  Dlg.ShowIn(Self);
end;

function THexagramWindow.ApplyCommitHistory(): Boolean;
begin
  Result := False;
  if FCommitMessages = nil then
    FCommitMessages := TList<string>.Create();
  if FSettings.CommitMessageHistory then
    FCommit.SetMessageHistory(FCommitMessages)
  else
  begin
    FCommit.SetMessageHistory(nil);
    Result := FCommitMessages.Count > 0;
    FCommitMessages.Clear();
  end;
end;

{ Rollback… asks first, as IntelliJ IDEA does: the changes are lost. }
procedure THexagramWindow.AskRollback();
var
  Paths: TList<string>;
  Dlg: TDialog;
  L: TLabel;
  What: string;
begin
  Paths := FCommit.CheckedPaths();
  if (FVcs = nil) or (Paths.Count = 0) then
    Exit;
  if Paths.Count = 1 then
    What := BaseName(Paths[0])
  else
    What := IntToStr(Paths.Count) + ' files';
  Dlg := TDialog.Create('Rollback Changes');
  L := TLabel.Create(Dlg.Content(), 'Roll back ' + What + ' to HEAD?' + #10 +
    'Their changes, saved or not, are lost; added files become unversioned.');
  L.Layout.HAlign := alStart;
  Dlg.AddButton('Cancel', drCancel);
  Dlg.AddButton('Rollback', drYes, True);
  Dlg.OnResult := procedure [Weak Self] (AResult: TDialogResult)
    begin
      if (Self <> nil) and (AResult = drYes) then
        Self.DoRollback(Paths);
    end;
  Dlg.ShowIn(Self);
end;

{ git writes the files; their editors show the disk's text again (Local
  History keeps what they had unsaved). }
procedure THexagramWindow.DoRollback(APaths: TList<string>);
var
  P: string;
begin
  if FVcs = nil then
    Exit;
  try
    FVcs.Rollback(APaths);
  except
    on E: EVcsError do
    begin
      FCommit.ShowNote(E.Message);
      FStatus.SetField(0, 'Rollback failed');
      RefreshVcs();
      Exit;
    end;
  end;
  for P in APaths do
    FEditors.ReloadFromDisk(FVcs.AbsolutePath(P));
  FCommit.ShowNote('');
  if APaths.Count = 1 then
    FStatus.SetField(0, BaseName(APaths[0]) + ' rolled back')
  else
    FStatus.SetField(0, IntToStr(APaths.Count) + ' files rolled back');
  RefreshVcs();
end;

procedure THexagramWindow.ShowChangeDiff(const ARelPath: string);
var
  Path, Head, Current: string;
  V: TDiffViewer;
begin
  if FVcs = nil then
    Exit;
  Path := FVcs.AbsolutePath(ARelPath);
  ChangeTexts(ARelPath, Head, Current);
  { Its own tab: a box for each change, saying whether it is committed. }
  V := FEditors.OpenDiff('commit:' + Path, BaseName(Path) + ' (HEAD)', Path, 'HEAD', Head, 'Your version', Current);
  ShowChangeBoxes(V, ARelPath, Head, Current);
end;

{ HEAD moved (a commit, a pull, a checkout): the diffs opened from the
  Commit tool window compare the new HEAD, in their places. }
procedure THexagramWindow.RefreshChangeDiffs();
var
  I: Int;
  V: TDiffViewer;
  Rel, Head, Current: string;
begin
  if FVcs = nil then
    Exit;
  for I := 0 to FEditors.TabCount() - 1 do
  begin
    V := FEditors.DiffAt(I);
    if (V = nil) or (Pos('commit:', V.Key) <> 0) then
      continue;
    Rel := FVcs.RelativePath(V.Path);
    if Rel = '' then
      continue;
    ChangeTexts(Rel, Head, Current);
    V.ShowTexts(V.Path, 'HEAD', Head, 'Your version', Current);
    ShowChangeBoxes(V, Rel, Head, Current);
  end;
end;

{ The Commit tool window's choices changed (a commit took them): the
  diffs opened from it tick their changes as it now says.  A refresh may
  already show the new HEAD, read before the commit reported. }
procedure THexagramWindow.RetickChangeDiffs();
var
  I: Int;
  V: TDiffViewer;
  Rel: string;
begin
  if FVcs = nil then
    Exit;
  for I := 0 to FEditors.TabCount() - 1 do
  begin
    V := FEditors.DiffAt(I);
    if (V = nil) or (Pos('commit:', V.Key) <> 0) then
      continue;
    Rel := FVcs.RelativePath(V.Path);
    if Rel <> '' then
      ShowChangeBoxes(V, Rel, V.View.Left.Text, V.View.Right.Text);
  end;
end;

{ HEAD's text of ARelPath (its original's, for a rename) and the
  editor's, or the disk's. }
procedure THexagramWindow.ChangeTexts(const ARelPath: string; out AHead, ACurrent: string);
var
  Path, HeadRel: string;
  D: TEditorDoc;
begin
  Path := FVcs.AbsolutePath(ARelPath);
  HeadRel := ARelPath;
  if (FVcsStatus <> nil) and (FVcsStatus.OriginalPath(ARelPath) <> '') then
    HeadRel := FVcsStatus.OriginalPath(ARelPath);
  if not FVcs.FileAt('HEAD', HeadRel, AHead) then
    AHead := '';
  ACurrent := '';
  D := FEditors.DocOf(Path);
  if D <> nil then
    ACurrent := D.Editor.Text
  else if FFs.Exists(Path) then
  begin
    try
      ACurrent := FFs.ReadText(Path);
    except
      on E: EFileError do
        ACurrent := '';
    end;
  end;
end;

procedure THexagramWindow.ShowChangeBoxes(V: TDiffViewer; const ARelPath, AHead, ACurrent: string);
var
  View: TDiffView;
  Keys, Excl: TList<string>;
  Checked: Boolean;
  I: Int;
begin
  Keys := HunkKeys(AHead, ACurrent);
  Excl := FCommit.Excluded(ARelPath);
  Checked := FCommit.IsChecked(ARelPath);
  V.View.IncludeBoxes := True;
  for I := 0 to V.View.BlockCount() - 1 do
    V.View.SetBlockIncluded(I, Checked and (I < Keys.Count) and (Excl.IndexOf(Keys[I]) < 0));
  View := V.View;
  View.BlockToggled.DisconnectAll();
  View.BlockToggled.Connect(procedure [Weak Self] (AIndex: Int)
    begin
      if Self <> nil then
        Self.ChangeBoxToggled(ARelPath, Keys, View, AIndex);
    end);
end;

procedure THexagramWindow.ChangeBoxToggled(const ARelPath: string; AKeys: TList<string>; AView: TDiffView;
  AIndex: Int);
var
  Excl: TList<string>;
  I: Int;
begin
  if (AIndex < 0) or (AIndex >= AKeys.Count) then
    Exit;
  Excl := FCommit.Excluded(ARelPath);
  if not FCommit.IsChecked(ARelPath) then
  begin
    { A file left out, one change ticked: that change alone goes in. }
    Excl.Clear();
    for I := 0 to AKeys.Count - 1 do
      if I <> AIndex then
        Excl.Add(AKeys[I]);
    FCommit.SetChecked(ARelPath, True);
  end
  else if AView.BlockIncluded(AIndex) then
  begin
    while Excl.IndexOf(AKeys[AIndex]) >= 0 do
      Excl.Delete(Excl.IndexOf(AKeys[AIndex]));
  end
  else if Excl.IndexOf(AKeys[AIndex]) < 0 then
    Excl.Add(AKeys[AIndex]);
  { Every change cleared: the file is left out. }
  I := 0;
  while (I < AKeys.Count) and (Excl.IndexOf(AKeys[I]) >= 0) do
    I := I + 1;
  if I = AKeys.Count then
  begin
    Excl.Clear();
    FCommit.SetChecked(ARelPath, False);
  end;
  FCommit.SetExcluded(ARelPath, Excl);
end;

procedure THexagramWindow.ToggleGitLog();
begin
  ToggleBottom(GitPage);
  if (FWork.Collapsed = scNone) and (FBottom.Current = GitPage) and not FGitLog.HasCommits and not FLogLoading then
    LoadLog();
end;

procedure THexagramWindow.ShowCommitInLog(const AHash: string);
begin
  ShowBottom(GitPage);
  if FGitLog.HasCommits and not FLogLoading and FGitLog.SelectCommit(AHash) then
  begin
    FLogWanted := '';
    Exit;
  end;
  FLogWanted := AHash;
  { Not in a path's history: in the whole log, perhaps. }
  if FGitLog.Path() <> '' then
    FGitLog.SetPath('');
  if not FLogLoading then
    LoadLog();
end;

procedure THexagramWindow.ShowHistory(const APath: string);
var
  Rel: string;
begin
  if FVcs = nil then
  begin
    FStatus.SetField(0, 'The project is not in a Git working tree');
    Exit;
  end;
  Rel := '';
  if APath <> '' then
  begin
    Rel := FVcs.RelativePath(APath);
    if Rel = '' then
    begin
      FStatus.SetField(0, BaseName(APath) + ' is not in the Git working tree');
      Exit;
    end;
  end;
  FLogFollow := (Rel <> '') and not FFs.IsDirectory(APath);
  FGitLog.SetPath(Rel);
  ShowBottom(GitPage);
  LoadLog();
end;

procedure THexagramWindow.LoadLog();
var
  Repo: TGitRepository;
  Path: string;
  Follow: Boolean;
begin
  if FVcs = nil then
  begin
    FGitLog.ShowNote('The project is not in a Git working tree');
    Exit;
  end;
  if FLogLoading then
    Exit;
  FLogLoading := True;
  if FVcsStatus <> nil then
    FLogHead := FVcsStatus.Branch.Oid;
  FGitLog.ShowNote('Reading the log…');
  Repo := FVcs;
  Path := FGitLog.Path();
  Follow := FLogFollow;
  RunGit(function [Weak Self] (): TObject
    begin
      if Path = '' then
        Result := ReadLog(Repo, LogLimit)
      else
        Result := ReadFileLog(Repo, Path, Follow, LogLimit);
    end,
    procedure [Weak Self] (AResult: TObject)
    begin
      if Self <> nil then
        Self.LogLoaded(TLogResult(AResult));
    end);
end;

procedure THexagramWindow.LogLoaded(AResult: TLogResult);
var
  Wanted: string;
begin
  FLogLoading := False;
  { Another path was asked for while this one was read. }
  if (AResult <> nil) and (AResult.Path <> FGitLog.Path()) then
  begin
    LoadLog();
    Exit;
  end;
  if (AResult = nil) or (AResult.Error <> '') then
  begin
    if AResult = nil then
      FGitLog.ShowNote('git log failed')
    else
      FGitLog.ShowNote(AResult.Error);
    Exit;
  end;
  FGitLog.SetCommits(AResult.Commits);
  Wanted := FLogWanted;
  FLogWanted := '';
  if (Wanted <> '') and not FGitLog.SelectCommit(Wanted) then
    FStatus.SetField(0, 'Commit ' + Copy(Wanted, 0, 8) + ' is not among the newest ' + IntToStr(LogLimit) + ' commits');
end;

procedure THexagramWindow.LoadCommitFiles(C: TCommit);
var
  Repo: TGitRepository;
begin
  if FVcs = nil then
    Exit;
  Repo := FVcs;
  RunGit(function [Weak Self] (): TObject
    begin
      Result := ReadCommitFiles(Repo, C);
    end,
    procedure [Weak Self] (AResult: TObject)
    var
      F: TFilesResult;
    begin
      if (Self = nil) or (AResult = nil) then
        Exit;
      F := TFilesResult(AResult);
      if F.Error = '' then
        Self.FGitLog.ShowFiles(F.Hash, F.Files);
    end);
end;

end.
