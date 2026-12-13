// Run with esbuild and Node.js from the kubik/ directory containing src/.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const {execFileSync} = require("node:child_process");
function load(file) {
  const js = execFileSync("esbuild", [file, "--bundle", "--format=cjs", "--platform=node"], {encoding:"utf8"});
  const module = {exports:{}};
  new Function("module", js)(module);
  return module.exports;
}
const manager = load("src/manager/logic.ts");
const keys = load("src/kwin/keys.ts");
const table = fs.readFileSync("src/manager/logic.ts","utf8").split("const TEXTS = {")[1].split("} as const")[0];
const names = Array.from(table.matchAll(/^  (\w+): \[/gm), m => m[1]);
assert.equal(names.length,38);
const locales = {en_US:"en",pt_BR:"pt",pl_PL:"pl",fr_FR:"fr",de_DE:"de",es_ES:"es",ja_JP:"ja",ko_KR:"ko",zh_CN:"zh_CN",zh_TW:"zh_TW"};
const errors = [];
for (const [locale, lang] of Object.entries(locales)) {
  try {
    for (const mod of [manager,keys]) {
      assert.equal(mod.langOf(locale),lang);
      assert.equal(mod.langOf(locale.replace("_","-")),lang);
    }
    for (const key of names) {
      const orig = manager.tr("en",key), text = manager.tr(lang,key);
      assert(text.trim() && !/undefined|\ufffd/.test(text),key);
      assert.deepEqual(text.match(/%\d+/g), orig.match(/%\d+/g),key);
      if (lang !== "en" && key !== "title") assert.notEqual(text,orig,key);
      assert(!manager.tr(lang,key,123).includes("%1"));
    }
    const lines = keys.allShortcuts(lang);
    assert.equal(lines.length,18);
    const base = keys.allShortcuts("en");
    lines.forEach(({name,text,sequence},i) => {
      assert.equal(name,base[i].name);
      assert.equal(sequence,base[i].sequence);
      assert(text.startsWith("Kubik: ") && !text.includes("undefined"));
      if (lang !== "en") assert.notEqual(text,base[i].text,name);
    });
    const log = keys.shortcutText(lang,"logState");
    if (lang !== "en") assert.notEqual(log,keys.shortcutText("en","logState"));
    assert.equal(new Set([...lines.map(l => l.text),log]).size,19);
    console.log(locale,"PASS 38 manager texts, 19 shortcut labels, stable action IDs and sequences");
  } catch(e) { errors.push(locale+" "+e.message); }
}
if (errors.length) { console.error(errors.join("\n")); process.exit(1); }
for (const mod of [manager,keys]) {
  assert.equal(mod.langOf("zh-Hant-HK"),"zh_TW");
  assert.equal(mod.langOf("zh-Hans-CN"),"zh_CN");
  assert.equal(mod.langOf("ptx"),"en");
}
