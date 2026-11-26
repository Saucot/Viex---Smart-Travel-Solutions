import fs from "fs";
import readline from "readline";
import { createClient } from "@supabase/supabase-js";
import dotenv from "dotenv";

dotenv.config({ path: ".env.local" });

const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL;
const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;

if (!supabaseUrl || !serviceKey) {
  console.error("Falta NEXT_PUBLIC_SUPABASE_URL o SUPABASE_SERVICE_ROLE_KEY en .env.local");
  process.exit(1);
}

const supabase = createClient(supabaseUrl, serviceKey);

const RUTA_TXT = process.argv[2];
if (!RUTA_TXT) {
  console.error('Uso: node scripts/importar-sepomex.mjs "C:\\ruta\\a\\CPdescarga.txt"');
  process.exit(1);
}

async function importar() {
  const stream = fs.createReadStream(RUTA_TXT, { encoding: "latin1" });
  const rl = readline.createInterface({ input: stream, crlfDelay: Infinity });

  let lote = [];
  let total = 0;
  let lineaNum = 0;

  for await (const linea of rl) {
    lineaNum++;
    if (lineaNum <= 2 || !linea.trim()) continue;

    const cols = linea.split("|");
    const cp = (cols[0] || "").trim().padStart(5, "0");
    if (!/^\d{5}$/.test(cp)) continue;

    lote.push({
      codigo_postal: cp,
      asentamiento: (cols[1] || "").trim(),
      tipo: (cols[2] || "").trim() || null,
      municipio: (cols[3] || "").trim(),
      estado: (cols[4] || "").trim(),
      ciudad: (cols[5] || "").trim() || null,
      clave_estado: (cols[7] || "").trim() || null,
      clave_municipio: (cols[11] || "").trim() || null,
      clave_asentamiento: (cols[12] || "").trim() || null,
    });

    if (lote.length === 1000) {
      const { error } = await supabase.from("sepomex_asentamientos").insert(lote);
      if (error) throw error;
      total += lote.length;
      console.log(`Insertados: ${total} registros...`);
      lote = [];
    }
  }

  if (lote.length > 0) {
    const { error } = await supabase.from("sepomex_asentamientos").insert(lote);
    if (error) throw error;
    total += lote.length;
  }

  console.log(`¡Listo! Total de asentamientos importados: ${total}`);
}

importar().catch((err) => {
  console.error("Error al importar:", err);
  process.exit(1);
});