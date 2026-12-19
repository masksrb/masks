#!/usr/bin/env node
import { readFileSync, writeFileSync } from "node:fs";
import { join, relative } from "node:path";

const ROOT = join(import.meta.dirname, "..", "..");
const PAGES = ["docs/src/content/docs/build/security.mdx"].map((page) => join(ROOT, page));
const BLOB = "https://github.com/masksrb/masks/blob/main";
const DEFINITION = /^\[([a-z0-9-]+)\]: \S+ "Proven by “(.+)” in (\S+)"$/gm;
const MARK = /\[✓\]\[([a-z0-9-]+)\]/g;

const problems = [];

function declared(file, name) {
  let body;

  try {
    body = readFileSync(join(ROOT, file), "utf8");
  } catch {
    return { missing: `names ${file}, which does not exist` };
  }

  const lines = body.split("\n").flatMap((line, index) => (line.trim() === `test "${name}" do` ? [index + 1] : []));

  if (lines.length === 0) return { missing: `names a test ${file} does not declare: ${name}` };
  if (lines.length > 1) return { missing: `names a test ${file} declares more than once: ${name}` };

  return { line: lines[0] };
}

for (const path of PAGES) {
  const page = relative(ROOT, path);
  const source = readFileSync(path, "utf8");
  const marks = new Set([...source.matchAll(MARK)].map((match) => match[1]));
  const defined = new Set();

  const written = source.replace(DEFINITION, (line, id, name, file) => {
    const found = declared(file, name);

    if (defined.has(id)) problems.push(`${page} defines the proof ${id} twice`);
    if (!marks.has(id)) problems.push(`${page} defines the proof ${id}, and no check mark uses it`);
    if (found.missing) problems.push(`${page} ${found.missing}`);

    defined.add(id);

    return found.line ? `[${id}]: ${BLOB}/${file}#L${found.line} "Proven by “${name}” in ${file}"` : line;
  });

  for (const id of marks) if (!defined.has(id)) problems.push(`${page} has a check mark for ${id}, which names no test`);

  if (marks.size === 0) problems.push(`${page} has no check marks`);
  if (problems.length === 0 && written !== source) writeFileSync(path, written);
}

for (const problem of problems) console.error(problem);

if (problems.length) process.exit(1);
