"""Wiring audit: every capability the engine exposes must be reachable from a screen, or be listed here as
deliberately internal with a reason. Run it before a release; it exits non-zero when a command has no path.

The mapping is the one thing this script cannot infer, so it is written out. When a CommandType is added, this
file fails until it is either wired to a bridge method the UI calls, or recorded below as internal.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BRIDGE = ROOT / "src/GrandStrategy.Presentation/GameBridge.cs"
COMMANDS = ROOT / "src/GrandStrategy.Sim/Commands/CommandType.cs"
APP = ROOT / "web/app.js"
OUT = ROOT / "docs/wiring-audit.md"

# CommandType -> (bridge method, screen that reaches it)
WIRED = {
    "SelectProvince": ("selectprovince", "map tap"),
    "PauseClock": ("pause", "bottom bar play/pause"),
    "ResumeClock": ("resume", "bottom bar play/pause"),
    "SetSpeed": ("speed", "bottom bar speed"),
    "RecruitArmy": ("recruit", "province drawer"),
    "MoveArmy": ("move", "army drawer"),
    "MergeArmies": ("merge", "army drawer"),
    "DisbandArmy": ("disband", "army drawer"),
    "SetTaxRate": ("tax", "menu"),
    "BuildFortification": ("fort", "province drawer build row"),
    "BuildBuilding": ("build", "province drawer build row"),
    "ToggleAutomation": ("automation", "menu toggles"),
    "SetGovernment": ("government", "nation drawer government row"),
    "AppointMinister": ("minister", "nation drawer ministry row"),
    "DeclareWar": ("war", "province drawer actions"),
    "OfferPeace": ("peace", "province drawer actions"),
    "AcceptPeace": ("acceptpeace", "diplomacy sheet"),
    "ProposeAlliance": ("alliance", "province drawer actions"),
    "AcceptAlliance": ("acceptalliance", "diplomacy sheet"),
    "BreakTreaty": ("breaktreaty", "diplomacy sheet"),
    "OfferTribute": ("tribute", "diplomacy sheet"),
    "DemandSubmission": ("submit", "diplomacy sheet submit button"),
    "BatchBuild": ("batchbuild", "province drawer build row with a selection"),
    "FundNuclearProgramme": ("fundnuclear", "nation drawer nuclear block"),
    "NuclearStrike": ("nukestrike", "province drawer actions"),
    "BuyTanks": ("tanks", "army drawer actions"),
    "BuyPlanes": ("planes", "army drawer actions"),
    "AcceptSubmission": ("acceptsubmission", "nation drawer demand block"),
    "RefuseSubmission": ("refusesubmission", "nation drawer demand block"),
    "RefusePeace": ("refusepeace", "nation drawer peace offer block"),
    "ApplyCheat": ("cheat", "console sheet (menu)"),
    "FundRebels": ("rebels", "diplomacy sheet"),
    "RunSpyMission": ("spy", "province drawer actions"),
    "InviteAlliance": ("invite", "alliance sheet: invite a neighbour"),
    "AidAlly": ("aid", "alliance sheet: aid a member"),
    "LendToNation": ("lend", "debts sheet: lend a nation"),
    "StartResearch": ("startresearch", "bottom bar research sheet"),
    "BuildAirWing": ("buildair", "bottom bar air sheet"),
    "SetAirMission": ("airmission", "bottom bar air sheet"),
    "DisbandAirWing": ("disbandair", "bottom bar air sheet"),
    "BuildFleet": ("buildfleet", "bottom bar navy sheet"),
    "MoveFleet": ("movefleet", "bottom bar navy sheet"),
    "SetFleetMission": ("fleetmission", "bottom bar navy sheet"),
    "DisbandFleet": ("disbandfleet", "bottom bar navy sheet"),
    "BuildBase": ("buildbase", "province drawer base sheet"),
    "RequestBase": ("requestbase", "province drawer base sheet"),
    "CloseBase": ("closebase", "province drawer base sheet"),
    "TakeImfLoan": ("imfloan", "debts sheet: Fund programme"),
    "ToggleSelectProvince": ("selecttoggle", "map tap while the brush is on"),
    "ClearSelection": ("clearselection", "bottom bar: clear the selection"),
}

# capabilities with no player-facing path, and why
INTERNAL = {
    "AssignGeneral": "no generals in the simulation yet: the field exists, nothing produces one",
    "SetStance": "standing orders are set by the AI policy, not by the player, until the stance screen lands",
    "SetStandingOrders": "AI policy configuration, not a player action",
    "AdvanceWorld": "the clock advances through tick/pause/resume",
    "ClaimNation": "single player: the nation is chosen at the start screen",
    "SetScenarioGoal": "scenario goals are read from the map, not chosen in play",
    "None": "sentinel",
}

# bridge methods the UI never needs to call directly
READ_ONLY = {
    "boot", "newgame", "state", "tick", "why", "catchup", "book", "score", "memory",
    "save", "load", "map", "selectprovince", "selectarmy",
}


def bridge_methods():
    text = BRIDGE.read_text(encoding="utf-8")
    return set(re.findall(r'case "([a-z]+)":', text))


def command_types():
    text = COMMANDS.read_text(encoding="utf-8")
    body = text.split("enum CommandType", 1)[1]
    return re.findall(r"^\s{8}([A-Z][A-Za-z]+)\s*=\s*\d+", body, re.M)


def ui_calls():
    """Methods the page can actually reach: a literal GS.call('x'), or the name appearing as a string literal
    anywhere in the page (the drawer dispatches build/fort through a variable, and menu rows go through
    GS.call(id, ...) with ids the bridge itself supplies)."""
    text = APP.read_text(encoding="utf-8")
    calls = set(re.findall(r"GS\.call\('([a-z]+)'", text))
    calls |= set(re.findall(r"'([a-z]+)'", text))
    calls |= set(re.findall(r'"([a-z]+)"', text))
    return calls


def panel_action_ids():
    text = BRIDGE.read_text(encoding="utf-8")
    return set(re.findall(r'Action\("([a-z]+)"', text))


def main():
    methods = bridge_methods()
    commands = command_types()
    calls = ui_calls() | panel_action_ids()

    rows = []
    failures = []
    for command in commands:
        if command in INTERNAL:
            rows.append((command, "-", "-", "internal: " + INTERNAL[command]))
            continue
        wired = WIRED.get(command)
        if not wired:
            failures.append("%s: no bridge method and not recorded as internal" % command)
            rows.append((command, "missing", "missing", "NOT REACHABLE"))
            continue
        method, screen = wired
        if method not in methods:
            failures.append("%s: bridge method %s does not exist" % (command, method))
            rows.append((command, method, screen, "bridge method missing"))
            continue
        if method not in calls:
            failures.append("%s: bridge method %s is never called by the UI" % (command, method))
            rows.append((command, method, screen, "no UI call"))
            continue
        rows.append((command, method, screen, "reachable"))

    for method in sorted(methods):
        if method in READ_ONLY:
            continue
        if method not in calls:
            rows.append(("-", method, "-", "bridge endpoint with no UI call"))
            failures.append("%s: bridge endpoint with no UI call" % method)

    reachable = sum(1 for row in rows if row[3] == "reachable")
    lines = [
        "# Wiring audit",
        "",
        "Generated by `tools/audit/wiring.py`. Re-run it before a release: it fails when an engine command has no",
        "screen that reaches it, or when a bridge endpoint exists that no screen calls.",
        "",
        "| command | bridge method | screen | state |",
        "| --- | --- | --- | --- |",
    ]
    for row in rows:
        lines.append("| %s | %s | %s | %s |" % row)
    lines += [
        "",
        "Commands reachable from a screen: %d of %d." % (reachable, len(commands)),
        "",
        "Capabilities recorded as internal, with the reason:" if INTERNAL else "",
    ]
    for command, reason in INTERNAL.items():
        lines.append("- `%s`: %s" % (command, reason))
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8")

    print("commands: %d, reachable: %d, bridge methods: %d" % (len(commands), reachable, len(methods)))
    if failures:
        print("FAILURES:")
        for failure in failures:
            print("  " + failure)
        return 1
    print("OK: every command has a screen, every bridge endpoint has a caller")
    return 0


if __name__ == "__main__":
    sys.exit(main())
