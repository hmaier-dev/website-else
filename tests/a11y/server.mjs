// Kleiner Testserver, der das Zusammenspiel auf dem Server nachstellt:
//  - liefert die gebaute Website aus (wie nginx)
//  - leitet die Backend-Pfade an das Go-Backend weiter (wie Traefik)
//  - setzt den Anmelde-Header für /manage/api (wie Authentik)
//
//   SITE_DIR=../../public BACKEND=http://127.0.0.1:3000 PORT=8099 node server.mjs
import http from 'node:http'
import fs from 'node:fs'
import path from 'node:path'

const root = path.resolve(process.env.SITE_DIR || '../../public')
const backend = new URL(process.env.BACKEND || 'http://127.0.0.1:3000')
const port = Number(process.env.PORT || 8099)

const types = {
  '.html': 'text/html; charset=utf-8', '.css': 'text/css', '.js': 'text/javascript',
  '.json': 'application/json', '.xml': 'application/xml', '.svg': 'image/svg+xml',
  '.webp': 'image/webp', '.png': 'image/png', '.jpg': 'image/jpeg', '.woff2': 'font/woff2',
}
const backendPaths = /^\/(events\/load|mailbox|shop\/api|manage\/api)(\/|$|\?)/

http.createServer((req, res) => {
  const url = new URL(req.url, 'http://x')
  if (backendPaths.test(url.pathname + url.search)) {
    const headers = { ...req.headers, 'x-authentik-username': 'a11y-test' }
    const p = http.request({ host: backend.hostname, port: backend.port, path: req.url, method: req.method, headers }, r => {
      res.writeHead(r.statusCode, r.headers)
      r.pipe(res)
    })
    p.on('error', e => { res.writeHead(502); res.end(String(e)) })
    req.pipe(p)
    return
  }
  let file = path.join(root, decodeURIComponent(url.pathname))
  if (!file.startsWith(root)) { res.writeHead(403); return res.end() }
  if (fs.existsSync(file) && fs.statSync(file).isDirectory()) file = path.join(file, 'index.html')
  if (!fs.existsSync(file)) {
    const notFound = path.join(root, '404.html')
    res.writeHead(404, { 'content-type': types['.html'] })
    return fs.existsSync(notFound) ? fs.createReadStream(notFound).pipe(res) : res.end('nicht gefunden')
  }
  res.writeHead(200, { 'content-type': types[path.extname(file)] || 'application/octet-stream' })
  fs.createReadStream(file).pipe(res)
}).listen(port, () => console.log(`Testserver: http://localhost:${port} (Website: ${root}, Backend: ${backend.origin})`))
