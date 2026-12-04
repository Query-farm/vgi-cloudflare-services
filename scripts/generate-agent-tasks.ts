/** Keep the private L3 graders aligned with public metadata. No remote calls. */
import { CATALOG } from "../src/catalog.ts";

const entries = CATALOG.schemas.flatMap((entry) =>
  (entry.functions ?? []).map((fn) => {
    const example = fn.meta.examples?.[0];
    if (!example) throw new Error(`Missing example for ${fn.meta.name}`);
    return `  - name: ${entry.path?.[0]}_${fn.meta.name}\n    reference_sql: ${JSON.stringify(example.sql)}\n`;
  }),
);
await Bun.write(
  new URL("../vgi-agent-tests.yaml", import.meta.url),
  "# Optional L3 tasks need authorized resources or a configured fixture; make check uses offline SQL tests.\ntasks:\n" +
    entries.join(""),
);
