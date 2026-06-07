const fs = require("fs");
const path = require("path");
const readline = require("readline");
const jison = require("jison");

function createParser() {
  const l = console.log,
    w = console.warn,
    sw = process.stdout.write,
    se = process.stderr.write;
  console.log = console.warn = () => {};
  process.stdout.write = () => {};
  process.stderr.write = () => {};
  const p = new jison.Parser(fs.readFileSync("analisador.jison", "utf8"));
  console.log = l;
  console.warn = w;
  process.stdout.write = sw;
  process.stderr.write = se;
  return p;
}

const DIR = path.join(__dirname, "entradas");
const files = fs
  .readdirSync(DIR)
  .filter((f) => f.toLowerCase().endsWith(".txt"))
  .sort();

function test(f) {
  const fp = path.isAbsolute(f) ? f : path.join(DIR, f);
  try {
    // Recria o parser para cada arquivo para garantir estado limpo
    const p = createParser();
    p.parse(fs.readFileSync(fp, "utf8"));
    console.log(`✓ ${path.basename(fp)} analisado com sucesso!`);
  } catch (e) {
    console.log(`✗ Erro ao analisar ${path.basename(fp)}:`);
    console.log(e.message);
  }
}

const arg = process.argv[2];
if (arg) {
  if (arg === "all") {
    files.forEach(test);
    process.exit(0);
  }
  if (/^\d+$/.test(arg)) {
    const i = parseInt(arg, 10) - 1;
    if (i >= 0 && i < files.length) {
      test(files[i]);
      process.exit(0);
    } else {
      console.error("Índice inválido.");
      process.exit(1);
    }
  }
  test(arg);
  process.exit(0);
}

function loop() {
  console.log("Arquivos em entradas/:");
  files.forEach((f, i) => console.log(`  ${i + 1}) ${f}`));
  const rl = readline.createInterface({
    input: process.stdin,
    output: process.stdout,
  });
  rl.question(
    'Escolha um número, nome do arquivo, "a" para todos, ou "q" para sair: ',
    (ans) => {
      rl.close();
      const c = ans.trim();
      if (!c) return loop();
      if (c.toLowerCase() === "q") return;
      if (c.toLowerCase() === "a") {
        files.forEach(test);
        return loop();
      }
      if (/^\d+$/.test(c)) {
        const i = parseInt(c, 10) - 1;
        i >= 0 && i < files.length
          ? test(files[i])
          : console.error("Índice inválido.");
        return loop();
      }
      test(c);
      return loop();
    }
  );
}
loop();
