// Prints the changes between two GraphQL schemas, for `diff`.
//
//   node diff.cjs <old.graphql> <new.graphql> <markdown|json> [rule...]
//
// Rules are GraphQL Inspector's diff rules by name, as for
// `graphql-inspector diff --rule`.
"use strict";

const fs = require("fs");
const { buildSchema } = require("graphql");
const { diff, DiffRule, CriticalityLevel } = require("@graphql-inspector/core");

async function main() {
  const [oldPath, newPath, format, ...ruleNames] = process.argv.slice(2);
  const load = (p) => buildSchema(fs.readFileSync(p, "utf8"));
  const rules = ruleNames.map((name) => {
    const rule = DiffRule[name];
    if (!rule) throw new Error(`codegen.graphql.diff: no diff rule named ${name}`);
    return rule;
  });
  rules.push(DiffRule.simplifyChanges);
  const changes = await diff(load(oldPath), load(newPath), rules);

  if (format === "json") {
    const out = changes.map((c) => ({
      type: c.type,
      level: c.criticality.level,
      message: c.message,
      path: c.path ?? null,
      reason: c.criticality.reason ?? null,
    }));
    process.stdout.write(JSON.stringify(out, null, 2) + "\n");
    return;
  }

  const sections = [
    ["Breaking changes", CriticalityLevel.Breaking],
    ["Dangerous changes", CriticalityLevel.Dangerous],
    ["Non-breaking changes", CriticalityLevel.NonBreaking],
  ];
  const lines = [];
  for (const [title, level] of sections) {
    const matching = changes.filter((c) => c.criticality.level === level);
    if (matching.length === 0) continue;
    if (lines.length > 0) lines.push("");
    lines.push(`## ${title}`, "");
    for (const c of matching) lines.push(`- ${c.message}`);
  }
  if (lines.length === 0) lines.push("No changes.");
  process.stdout.write(lines.join("\n") + "\n");
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
