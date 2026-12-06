// Static checks for the addon, to run before copying it to the game (there is no Lua runtime here):
//   1. every .lua of the .toc parses (Lua 5.1 syntax)
//   2. no file goes over Lua's hard limits: 200 local variables in the main chunk, 60 upvalues in a function
//      (WoW refuses to load the whole file when one is passed, and the addon is simply dead)
//   3. no unknown global is read (a typo, or a local that was moved to another file, shows up here)
//   4. no local variable is declared and never used
//
//   npm install luaparse        (once, in this folder)
//   node tools/verify.js
const fs = require("fs");
const path = require("path");
const luaparse = require("luaparse");

const root = path.resolve(__dirname, "..");
const toc = fs.readFileSync(path.join(root, fs.readdirSync(root).find(f => f.endsWith(".toc"))), "utf8");
const files = toc.split(/\r?\n/).filter(l => l && !l.startsWith("#") && l.trim().endsWith(".lua"))
    .map(l => l.trim().replace(/\\/g, "/")).filter(f => !f.startsWith("Libs/"));

// what the game provides and the addon may read (Lua itself and the WoW API), plus the globals the addon owns
const KNOWN = new Set(`BreakUpLargeNumbers C_AddOnProfiler GetAddOnMemoryUsage UpdateAddOnMemoryUsage GetNumGroupMembers IsInInstance VPB_PERF_ADDONS debugprofilestop collectgarbage select IsSubmerged IsSwimming C_AddOns C_CurveUtil C_Item C_MountJournal C_Spell C_SpellBook C_Texture C_Timer
C_UnitAuras CopyTable CreateColor CreateFrame EditModeExpandedWarningFrame EditModeManagerExpandedFrame EditModeManagerFrame
Enum EventRegistry GameTooltip GameTooltip_Hide GetAddOnMetadata GetCVar GetLocale GetNumSpellTabs GetSpellBookItemName
GetSpellTabInfo GetTime InCombatLockdown IsInGroup IsPlayerSpell IsShiftKeyDown IsSpellKnown MinimalSliderWithSteppersMixin
PartyFrame PetFrame PetFrameHealthBar PetFrameHealthBarText PetFrameManaBar PetFrameManaBarText PetFrameTexture PetName
PetPortrait PetPortraitMask PlaySound PlaySoundFile PowerBarColor ReloadUI SOUNDKIT SecondsToTime SetCVar SetPortraitTexture
Settings SlashCmdList StopSound UIParent UISpecialFrames UnitCastingDuration UnitCastingInfo UnitChannelDuration
UnitChannelInfo UnitEmpoweredChannelDuration UnitExists UnitFramePortrait_Update UnitGUID UnitIsDead UnitHealth UnitHealthMax UnitName
UnitPower UnitPowerMax UnitPowerType _G date geterrorhandler ipairs issecretvalue math next pairs pcall print setmetatable
string table tinsert tonumber tostring type unpack wipe xpcall VPBUI LibStub
SLASH_VANILLAPARTYBUFFS1 SLASH_VANILLAPARTYBUFFS2 VanillaPartyBuffsDB VanillaPartyBuffsPersonajeDB`.split(/\s+/));

// globals specific to this addon (its saved variables, slash command variables, frames of other addons...), one file per
// project so this script is the same everywhere
const extra = path.join(__dirname, "known-globals.txt");
if (fs.existsSync(extra)) fs.readFileSync(extra, "utf8").split(/\s+/).filter(Boolean).forEach(name => KNOWN.add(name));

let problems = 0;
function report(file, line, text) { problems++; console.log(`${file}:${line}: ${text}`); }

for (const file of files) {
    let ast;
    try {
        ast = luaparse.parse(fs.readFileSync(path.join(root, file), "utf8"), { luaVersion: "5.1", locations: true });
    } catch (err) { report(file, err.line || 0, "syntax: " + err.message); continue; }

    // ---- scopes: unused locals, unknown globals, upvalues per function, locals alive in the main chunk
    const scopes = [new Map()];
    const fns = [{ id: 0, up: new Set(), line: 0, name: "main" }];
    const allFns = [];
    const declared = [];
    let nextId = 0;
    const declare = (name, line, kind) => {
        const d = { name, line, kind, reads: 0, fn: fns[fns.length - 1].id };
        scopes[scopes.length - 1].set(name, d); declared.push(d);
    };
    const use = (name, line) => {
        for (let i = scopes.length - 1; i >= 0; i--) {
            const d = scopes[i].get(name);
            if (d) {
                d.reads++;
                for (let k = fns.length - 1; k >= 0 && fns[k].id !== d.fn; k--) fns[k].up.add(name + "#" + d.fn);
                return;
            }
        }
        if (!KNOWN.has(name)) report(file, line, `unknown global '${name}'`);
    };
    const block = b => { scopes.push(new Map()); b.forEach(stmt); scopes.pop(); };
    const fn = (n, name) => {
        const info = { id: ++nextId, up: new Set(), line: n.loc.start.line, name };
        fns.push(info); scopes.push(new Map());
        n.parameters.forEach(p => { if (p.type === "Identifier") declare(p.name, p.loc.start.line, "param"); });
        n.body.forEach(stmt);
        scopes.pop(); fns.pop(); allFns.push(info);
    };
    const expr = e => {
        if (!e) return;
        switch (e.type) {
            case "Identifier": use(e.name, e.loc.start.line); break;
            case "FunctionDeclaration": fn(e, "anonymous"); break;
            case "BinaryExpression": case "LogicalExpression": expr(e.left); expr(e.right); break;
            case "UnaryExpression": expr(e.argument); break;
            case "MemberExpression": expr(e.base); break;
            case "IndexExpression": expr(e.base); expr(e.index); break;
            case "CallExpression": expr(e.base); e.arguments.forEach(expr); break;
            case "TableCallExpression": expr(e.base); expr(e.arguments); break;
            case "StringCallExpression": expr(e.base); break;
            case "TableConstructorExpression": e.fields.forEach(f => { if (f.type === "TableKey") expr(f.key); expr(f.value); }); break;
        }
    };
    const stmt = st => {
        switch (st.type) {
            case "LocalStatement": st.init.forEach(expr); st.variables.forEach(v => declare(v.name, v.loc.start.line, "local")); break;
            case "AssignmentStatement": st.init.forEach(expr); st.variables.forEach(v => { if (v.type === "Identifier") use(v.name, v.loc.start.line); else expr(v); }); break;
            case "CallStatement": expr(st.expression); break;
            case "FunctionDeclaration":
                if (st.isLocal) { declare(st.identifier.name, st.loc.start.line, "function"); fn(st, st.identifier.name); }
                else { if (st.identifier) { if (st.identifier.type === "Identifier") use(st.identifier.name, st.loc.start.line); else expr(st.identifier); } fn(st, "function"); }
                break;
            case "IfStatement": st.clauses.forEach(c => { expr(c.condition); block(c.body); }); break;
            case "WhileStatement": expr(st.condition); block(st.body); break;
            case "RepeatStatement": block(st.body); expr(st.condition); break;
            case "DoStatement": block(st.body); break;
            case "ForNumericStatement": expr(st.start); expr(st.end); expr(st.step); scopes.push(new Map()); declare(st.variable.name, st.loc.start.line, "for"); block(st.body); scopes.pop(); break;
            case "ForGenericStatement": st.iterators.forEach(expr); scopes.push(new Map()); st.variables.forEach(v => declare(v.name, st.loc.start.line, "for")); block(st.body); scopes.pop(); break;
            case "ReturnStatement": st.arguments.forEach(expr); break;
        }
    };
    ast.body.forEach(stmt);

    // locals alive at once in the main chunk (a do ... end frees its own)
    const peak = body => {
        let alive = 0, top = 0;
        for (const st of body) {
            if (st.type === "LocalStatement") alive += st.variables.length;
            else if (st.type === "FunctionDeclaration" && st.isLocal) alive += 1;
            else if (st.type === "DoStatement") top = Math.max(top, alive + peak(st.body));
            else if (st.type === "IfStatement") st.clauses.forEach(c => { top = Math.max(top, alive + peak(c.body)); });
            else if (st.type === "ForNumericStatement" || st.type === "ForGenericStatement") top = Math.max(top, alive + 4 + peak(st.body));
            top = Math.max(top, alive);
        }
        return top;
    };
    const locals = peak(ast.body);
    if (locals > 190) report(file, 1, `main chunk has ${locals} local variables (Lua refuses to load at 200)`);
    for (const f of allFns) if (f.up.size > 55) report(file, f.line, `function '${f.name}' has ${f.up.size} upvalues (Lua refuses to load at 60)`);
    for (const d of declared) {
        if (d.reads === 0 && (d.kind === "local" || d.kind === "function") && !d.name.startsWith("_")) report(file, d.line, `local '${d.name}' is never used`);
    }
    console.log(`${file}: ${locals} locals in the main chunk`);
}
console.log(problems === 0 ? "OK, nothing to report" : `${problems} problem(s)`);
process.exit(problems === 0 ? 0 : 1);
