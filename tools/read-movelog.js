// Reads the movement log (diagnosticoMovimiento) that /vpb movelog or /bb movelog saved in the character's variables.
// The game writes the file on /reload or on exit. Usage:
//   node tools/read-movelog.js "<...>/SavedVariables/VanillaPartyBuffs.lua" [--all] [--last N]
// It prints a summary (what moved, by whom, what the game did to the frames), the lines that deserve a look
// (ping-pongs, writes by "game?" / "other?") and the last lines of the log.
const fs = require("fs");
const luaparse = require("luaparse");

const file = process.argv[2];
if (!file) { console.log("usage: node tools/read-movelog.js <SavedVariables file> [--all] [--last N]"); process.exit(1); }
const all = process.argv.includes("--all");
const lastIndex = process.argv.indexOf("--last");
const last = lastIndex > 0 ? Number(process.argv[lastIndex + 1]) || 60 : 60;

const ast = luaparse.parse(fs.readFileSync(file, "utf8"), { luaVersion: "5.1" });
function value(node) {
    switch (node.type) {
        case "NumericLiteral": return node.value;
        case "StringLiteral": return node.value !== null && node.value !== undefined ? node.value : node.raw.slice(1, -1);
        case "BooleanLiteral": return node.value;
        case "NilLiteral": return null;
        case "UnaryExpression": return -value(node.argument);
        case "TableConstructorExpression": {
            const out = {};
            let index = 1;
            for (const field of node.fields) {
                if (field.type === "TableValue") out[index++] = value(field.value);
                else out[field.key.type === "Identifier" ? field.key.name : value(field.key)] = value(field.value);
            }
            return out;
        }
        default: return "?";
    }
}
const root = {};
for (const statement of ast.body) {
    if (statement.type === "AssignmentStatement") root[statement.variables[0].name] = value(statement.init[0]);
}
function find(object) {
    if (!object || typeof object !== "object") return null;
    if (object.diagnosticoMovimiento) return object.diagnosticoMovimiento;
    for (const key of Object.keys(object)) {
        const found = find(object[key]);
        if (found) return found;
    }
    return null;
}
const log = find(root);
if (!log) { console.log("no diagnosticoMovimiento in that file (record with the movelog command, then /reload)"); process.exit(0); }
const lines = Object.keys(log).map(Number).sort((a, b) => a - b).map(key => log[key]);
console.log(`${lines.length} lines\n`);

// ---- summary by cause
const causes = {};
for (const line of lines) {
    const match = line.match(/\| by (\S+)/);
    if (match) causes[match[1]] = (causes[match[1]] || 0) + 1;
}
console.log("changes by cause (lines written, slides are counted in the summaries):");
for (const [cause, count] of Object.entries(causes).sort((a, b) => b[1] - a[1])) console.log(`  ${String(count).padStart(5)}  ${cause}`);

// ---- totals of the per second summaries
const totals = {};
for (const line of lines) {
    const match = line.match(/ 1s: (.*)$/);
    if (!match) continue;
    for (const part of match[1].split(" ")) {
        const [name, times] = part.split("=");
        if (name && times) totals[name] = (totals[name] || 0) + Number(times);
    }
}
console.log("\nwhat the addon did (sum of the per second summaries):");
for (const [name, count] of Object.entries(totals).sort((a, b) => b[1] - a[1])) console.log(`  ${String(count).padStart(6)}  ${name}`);

// ---- what deserves a look
const suspicious = lines.filter(line => /PING-PONG|by game\?|by other\?/.test(line));
console.log(`\nto look at: ${suspicious.length} line(s) (ping-pong, or written by something that is not this addon)`);
for (const line of suspicious.slice(0, 40)) console.log("  " + line);
if (suspicious.length > 40) console.log(`  ... and ${suspicious.length - 40} more (use --all)`);

console.log(`\n${all ? "all the lines" : "the last " + last + " lines"}:`);
for (const line of all ? lines : lines.slice(-last)) console.log(line);
