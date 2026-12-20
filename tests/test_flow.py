"""Run the actual Lua adapters on synthetic hook sequences in two Lua VMs."""

import unittest
from pathlib import Path

try:
    from lupa import lua53, lua54
except ImportError:
    lua53 = lua54 = None

HERE = Path(__file__).parent
SCRIPTS = HERE.parent / "src/lua"
ADAPTER = (SCRIPTS / "RPD_ClaireB_Extended.lua").read_text("utf-8")
NOTES = (SCRIPTS / "rpd.lua").read_text("utf-8")
STUBS = (HERE / "flow_fixture.lua").read_text("utf-8")
LOAD = (
    "emit('goLoadGameData') emit('setupLoadGameData') assert(choose(1)==1) frame(0,4) "
)
EVENT = "frame(20051, 4) "
NEW = "emit('setupNewGame') assert(choose(3)==1) "


@unittest.skipUnless(lua53 and lua54, "install the pinned Lupa wheels to run Lua tests")
class FlowTests(unittest.TestCase):
    def cases(self, cases, script=ADAPTER):
        for lib in (lua53, lua54):
            for name, pair in cases.items():
                with self.subTest(lua=lib.LUA_VERSION, case=name):
                    vm = lib.LuaRuntime()
                    vm.execute(STUBS)
                    pre, steps = pair if isinstance(pair, tuple) else ("", pair)
                    vm.execute(pre)
                    vm.execute(script)
                    for i, block in enumerate(steps.split("|RESTART|")):
                        if i:
                            vm.execute("restart()")
                            vm.execute(script)
                        vm.execute(block)
                    vm.execute("if ui then ui() end")

    def test_selection_boundary_and_menu(self):
        cases = {
            "event": "start() " + EVENT + "success()",
            "playback": "start() playing=true frame() success()",
            "start flag": "start() started=true frame() success()",
            "skip edge": "start() started=true ended=true frame() success() assert(snapshot().status=='skip')",
            "old skip": "started=true ended=true start() frame(0,5) untouched()",
            "old event": NEW + EVENT + "untouched() frame() " + EVENT + "success()",
            "timeline late": "start() no_timeline=true frame(20051) untouched() no_timeline=false frame(20051) success()",
            "header mismatch": "start() header.ScenarioTypeValue=0 frame(20051) untouched()",
            "wrong route": "start() flow.current=0 frame(20051) untouched()",
            "no duplicate rewrite": "start() assert(choose(3)==3) frame(20051) untouched()",
            "failed setters": "start() setters_fail=true frame(20051,4) assert(#calls==2 and #changes==0 and snapshot().status=='unsafe')",
            "play twice": "start() frame(20051) success() emit('goTitle') start() frame(20051) assert(#calls==4 and #changes==4)",
            "repeated start": "start() emit('setupNewGame') frame() assert(snapshot().repeats==1) frame(20051) success()",
            "after transition": "start() frame(20051) success() emit('setupNewGame') assert(choose(3)==3) frame() assert(snapshot().repeats==1 and #calls==2)",
            "expired selection": "emit('setupNewGame') frame(0,301) assert(choose(3)==3) untouched()",
            "NoHD": (
                "profile='ClaireB-Extended-NoHD'",
                "start() frame(20051) success()",
            ),
        }
        for n in (0, 1, 2):
            cases[f"route {n}"] = (
                f"emit('setupNewGame') assert(choose({n})=={n}) frame() frame(20051) untouched()"
            )
        for hook in (
            "goTitle",
            "goResetGameToTitle",
            "goResult",
            "goResultExtra",
            "goLoadGameData",
            "setupLoadGameData",
            "goResetGameToStoryContinue",
        ):
            cases[hook] = (
                f"emit('setupNewGame') emit('{hook}') assert(choose(3)==3) frame() frame(20051) untouched()"
            )
        self.cases(cases)

    def test_retry_and_load_guards(self):
        cases = {
            "ordinary load": LOAD + EVENT + "untouched()",
            "normal second run save": "emit('setupLoadGameData') assert(choose(3)==3) frame(0,5) frame(20051) untouched()",
            "reload during intro": "start() " + LOAD + EVENT + "success()",
            "other game id": "start() header.GameId=44 " + LOAD + EVENT + "untouched()",
            "one tick apart": "start() header.GameStartTicks=header.GameStartTicks+1 "
            + LOAD
            + EVENT
            + "untouched()",
            "other run after match": "start() "
            + LOAD
            + "header.GameId=77 "
            + EVENT
            + "untouched()",
            "no positive id": "header.GameId=0 start() emit('goGameOver') "
            + LOAD
            + EVENT
            + "untouched()",
            "rounded ticks": "header.GameStartTicks=1.5 start() emit('goGameOver') "
            + LOAD
            + EVENT
            + "untouched()",
            "menu after death": "start() emit('goGameOver') emit('goTitle') frame(0,4) frame(20051) untouched()",
            "restart, no Load": "start() |RESTART| choose(1) frame(0,5) frame(20051) untouched()",
            "restart, own retry": "start() |RESTART| " + LOAD + EVENT + "success()",
            "restart, other route": "start() |RESTART| emit('setupLoadGameData') choose(0) frame(0,800) frame(20051) untouched()",
            "restart, other run": "start() |RESTART| header.GameStartTicks=header.GameStartTicks+1 "
            + LOAD
            + EVENT
            + "untouched()",
            "corrupt state": "start() disk['RPD_Opening.json'].run={} |RESTART| "
            + LOAD
            + EVENT
            + "untouched()",
            "second death": "start() emit('goGameOver') emit('goResetGameToStoryContinue') frame(0,4) emit('goGameOver') "
            + LOAD
            + EVENT
            + "success()",
            "post-intro checkpoint": "start() frame(20051) success() |RESTART| emit('setupLoadGameData') assert(choose(3)==3) frame(0,750) frame(20051) untouched()",
        }
        for hook in ("goGameOver", "goGameOverWhite", "goGameOverSimple"):
            cases[hook] = (
                f"start() emit('{hook}') emit('goResetGameToStoryContinue') "
                + LOAD
                + EVENT
                + "success()"
            )
        self.cases(cases)

    def test_incomplete_hook_set_and_diagnostics(self):
        blocked = (
            "emit('setupNewGame') assert(choose(3)==3) frame() frame(20051) untouched()"
        )
        cases = {
            "other profile": ("profile='LeonA'", blocked),
            "no stamp": ("profile=nil", blocked),
            "another selector": (
                "__re2_initial_scenario_new_game_only_loaded=true",
                blocked,
            ),
            "bad SDK": "fail_sdk=true frame() assert(snapshot().status=='fault') "
            + blocked,
            "read only": "unwritable=true start() frame(20051) assert(#warnings==1 and flow.current==3)",
            "small diagnostics": "for i=1,20 do emit('goTitle') start() frame(20051) end assert(#snapshot().history==16)",
            "idle": "start() frame(20051) local n,t,a=writes,timelineReads,accesses frame(0,12000) assert(writes==n and timelineReads==t and accesses-a<=101)",
        }
        for hook in (
            "setupNewGame",
            "goLoadGameData",
            "setupLoadGameData",
            "goResetGameToStoryContinue",
            "goGameOver",
            "goTitle",
            "goResetGameToTitle",
            "setScenarioType",
        ):
            for problem in ("broken", "missing"):
                cases[f"{hook} {problem}"] = (f"{problem}='{hook}'", blocked)
        for hook in ("get_CurrentScenarioType", "set_CurrentScenarioType", "timeline"):
            cases[hook] = (f"missing='{hook}'", blocked)
        self.cases(cases)

    def test_notes_preserve_original_keys_and_hold_to_view(self):
        self.cases(
            {
                "original keys": (
                    "disk['RPD_Notes.json']={page=2,['Leon A']={Code='keep'},['Claire B']={['Next stop']='old'},extra=9}",
                    "change='новое' button='Сохранить заметки' ui() local d=disk['RPD_Notes.json'] assert(d['Claire B']['Next stop']==change and d['Leon A'].Code=='keep' and d.extra==9 and d.page==2)",
                ),
                "overlay off": "frame(0,30) assert(#output==0 and writes==0)",
                "overlay on": "pressed=true frame() assert(#output==2)",
                "malformed": (
                    "disk['RPD_Notes.json']={['Leon A']='bad'}",
                    "button='Сохранить заметки' ui() assert(writes==0)",
                ),
            },
            NOTES,
        )
