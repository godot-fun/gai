import axios from "axios";

const client = axios.create({ proxy: false });
const base = "http://127.0.0.1:33714";
const urls = [
  "https://en.wikipedia.org/wiki/Playwright_(software)",
  "https://developer.mozilla.org/en-US/docs/Web/API/Element/getBoundingClientRect",
  "https://news.ycombinator.com/",
  "https://docs.github.com/en/actions",
];

async function main(): Promise<void> {
  let id = 1;
  for (const url of urls) {
    const sessionId = id++;
    await client.post(`${base}/browser/open`, { sessionId, url });
    const el = await client.post(`${base}/browser/observe`, { sessionId, mode: "elements" });
    const md = await client.post(`${base}/browser/observe`, { sessionId, mode: "markdown" });
    const snap: string = el.data.snapshot;
    const lines = snap.split("\n");
    const urlLines = lines.filter((line) => line.trimStart().startsWith("- /url:"));
    const absolute = urlLines.filter((line) => /\/url: (https?:|")/.test(line)).length;
    console.log(JSON.stringify({ url, elements: snap.length, truncated: snap.includes("snapshot truncated"), lines: lines.length, urlLines: urlLines.length, absoluteUrlLines: absolute, markdown: md.data.markdown.length }));
    await client.post(`${base}/browser/close`, { sessionId });
  }
}
main().catch((error) => {
  console.error((error as Error).message);
  process.exit(1);
});
