import { makeHandler } from "./handler.ts";

Deno.serve(makeHandler({
  env: (name) => Deno.env.get(name),
  fetch,
  now: Date.now,
  log: (entry) => console.log(JSON.stringify(entry)),
}));
