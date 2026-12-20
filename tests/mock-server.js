// Minimal mock of Valet's deploy API for tests. No dependencies.
// Prints its port on stdout once listening (port 0 = pick a free one).
const http = require("http");

const EVENTS = {
  evt_mock1: { status: 200, word: "success" }, // the event id returned by POST /deploy/ok
  evt_success: { status: 200, word: "success" },
  evt_error: { status: 502, word: "error", message: "boom" },
  evt_queued: { status: 202, word: "queued" }, // never terminal — for the timeout test
};

const server = http.createServer((req, res) => {
  const url = new URL(req.url, "http://localhost");

  if (url.pathname === "/healthz") {
    res.writeHead(200);
    res.end("ok");
    return;
  }

  const deployMatch = url.pathname.match(/^\/deploy\/([^/]+)$/);
  if (req.method === "POST" && deployMatch) {
    const token = deployMatch[1];
    if (token === "ok") {
      const base = `http://127.0.0.1:${server.address().port}`;
      res.writeHead(200, { "content-type": "application/json" });
      res.end(
        JSON.stringify({
          received: true,
          eventId: "evt_mock1",
          deployUrl: `${base}/deploy/ok`,
          statusUrl: `${base}/deploy/ok/status/evt_mock1`,
        }),
      );
      return;
    }
    if (token === "forbidden") {
      res.writeHead(403, { "content-type": "application/json" });
      res.end(JSON.stringify({ error: "Hook is disabled" }));
      return;
    }
    res.writeHead(404, { "content-type": "application/json" });
    res.end(JSON.stringify({ error: "Unknown token" }));
    return;
  }

  const statusMatch = url.pathname.match(/^\/deploy\/[^/]+\/status\/([^/]+)$/);
  if (req.method === "GET" && statusMatch) {
    const evt = EVENTS[statusMatch[1]];
    if (!evt) {
      res.writeHead(404, { "content-type": "application/json" });
      res.end(JSON.stringify({ error: "Unknown event" }));
      return;
    }
    if (req.headers.accept && req.headers.accept.includes("text/plain")) {
      res.writeHead(evt.status, { "content-type": "text/plain" });
      res.end(evt.word);
    } else {
      res.writeHead(evt.status, { "content-type": "application/json" });
      res.end(JSON.stringify({ status: evt.word, message: evt.message }));
    }
    return;
  }

  res.writeHead(404);
  res.end("not found");
});

server.listen(process.env.PORT || 0, "127.0.0.1", () => {
  console.log(server.address().port);
});
