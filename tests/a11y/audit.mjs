// Barrierefreiheitstest für die ganze Website (WCAG 2.2 AA + Best Practices von axe-core).
//
// Prüft:
//  1. jede gebaute Seite mit axe-core – auf Desktop (1280 px) und Handy (390 px)
//  2. jede Seite auf seitliches Scrollen bei 320 px (WCAG 1.4.10 "Umbruch")
//  3. Zustände, die erst durch Bedienung entstehen: Verwaltung (alle Bereiche,
//     Bearbeiten-Formular), gefüllter Warenkorb, abgeschicktes Kontaktformular
//  4. ein paar Tastatur-Abläufe (Sprunglink, Escape im Menü, Laufschrift anhalten)
//
// Erwartet einen laufenden Testserver (server.mjs) mit Backend dahinter.
//   BASE_URL=http://localhost:8099 SITE_DIR=../../public node audit.mjs
import fs from 'node:fs'
import path from 'node:path'
import { chromium } from 'playwright'
import { AxeBuilder } from '@axe-core/playwright'

const BASE = (process.env.BASE_URL || 'http://localhost:8099').replace(/\/$/, '')
const SITE_DIR = path.resolve(process.env.SITE_DIR || '../../public')
const TAGS = ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa', 'best-practice']

const failures = [] // { where, what, details[] }
const passed = []
const fail = (where, what, details = []) => {
  failures.push({ where, what, details })
  console.log(`✗ ${where}: ${what}`)
  for (const d of details) console.log(`    ${d}`)
}
const ok = where => { passed.push(where); console.log(`✓ ${where}`) }

// --- Testdaten im Backend anlegen --------------------------------------------
const day = offset => new Date(Date.now() + offset * 864e5).toISOString().slice(0, 10)
async function post(url, fields) {
  const r = await fetch(BASE + url, { method: 'POST', body: new URLSearchParams(fields) })
  if (!r.ok) throw new Error(`${url}: HTTP ${r.status} ${await r.text()}`)
}
async function seed() {
  const events = [
    { name: 'Poetry Slam in der Moritzbastei', date: day(10), place: 'Moritzbastei', city: 'Leipzig', link: 'https://example.org/slam' },
    { name: 'Einfach Elses Late Night Show', date: day(40), place: 'Werk 2', city: 'Leipzig', link: 'Eintritt: Spendenbasis' },
    { name: 'Lesebühne im Park', date: day(70), place: 'Clara-Zetkin-Park', city: 'Leipzig', link: '' },
    { name: 'Workshop Kreatives Schreiben', date: day(-30), place: 'Stadtbibliothek', city: 'Dresden', link: '' },
  ]
  for (const e of events) await post('/manage/api/events', { ...e, time: '20:00' })
  await post('/mailbox/contact', { name: 'Testperson', email: 'test@example.org', message: 'Hallo Else, eine Testnachricht.', approval: 'on' })
}

// --- Seiten aus dem gebauten Verzeichnis ----------------------------------------
function pages(dir = SITE_DIR, prefix = '/') {
  const out = []
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (entry.isFile() && entry.name === 'index.html') out.push(prefix)
    if (entry.isDirectory()) out.push(...pages(path.join(dir, entry.name), `${prefix}${entry.name}/`))
  }
  return out.sort()
}

async function axe(page, where) {
  const result = await new AxeBuilder({ page }).withTags(TAGS).analyze()
  if (result.violations.length === 0) return ok(where)
  for (const v of result.violations) {
    fail(where, `${v.impact}: ${v.id} – ${v.help}`, v.nodes.slice(0, 5).map(n =>
      `${n.target.join(' ')}  ${(n.failureSummary || '').split('\n').slice(1, 2).join(' ').trim()}`))
  }
}

const settle = page => page.waitForLoadState('networkidle').then(() => page.waitForTimeout(400))
const focused = page => page.evaluate(() => {
  const a = document.activeElement
  return a ? (a.getAttribute('aria-label') || a.textContent || a.id || a.tagName).trim().replace(/\s+/g, ' ') : ''
})

// --- Ablauf ---------------------------------------------------------------------
// CHROMIUM_PATH: optional eigener Browser (sonst der von `npx playwright install`)
const browser = await chromium.launch(process.env.CHROMIUM_PATH ? { executablePath: process.env.CHROMIUM_PATH } : {})
try {
  await seed()
  const all = pages()
  console.log(`${all.length} Seiten: ${all.join(' ')}\n`)

  // 1. Jede Seite, Desktop und Handy
  for (const [label, width] of [['Desktop', 1280], ['Handy', 390]]) {
    const ctx = await browser.newContext({ viewport: { width, height: 900 }, reducedMotion: 'no-preference' })
    const page = await ctx.newPage()
    for (const p of all) {
      await page.goto(BASE + p)
      await settle(page)
      await axe(page, `${p} (${label})`)
    }
    await ctx.close()
  }

  // 2. Umbruch bei 320 px
  {
    const ctx = await browser.newContext({ viewport: { width: 320, height: 800 } })
    const page = await ctx.newPage()
    for (const p of all) {
      await page.goto(BASE + p)
      await settle(page)
      const overflow = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth)
      if (overflow > 0) fail(`${p} (320 px)`, `steht ${overflow} px seitlich über (WCAG 1.4.10)`)
      else ok(`${p} (320 px, kein seitliches Scrollen)`)
    }
    await ctx.close()
  }

  // 3. Zustände nach Bedienung
  for (const [label, width] of [['Desktop', 1280], ['Handy', 390]]) {
    const ctx = await browser.newContext({ viewport: { width, height: 900 } })
    const page = await ctx.newPage()

    if (all.includes('/manage/')) {
      for (const area of ['bestellungen', 'nachrichten']) {
        await page.goto(`${BASE}/manage/#${area}`)
        await settle(page)
        await axe(page, `/manage/#${area} (${label})`)
      }
      await page.goto(`${BASE}/manage/`)
      await settle(page)
      await page.click('[data-scope-tab=past]')
      await page.waitForTimeout(400)
      await axe(page, `/manage/ vergangene Termine (${label})`)
      await page.click('[data-scope-tab=upcoming]')
      await page.locator('[hx-get$="/edit"]:visible').first().click()
      await settle(page)
      await axe(page, `/manage/ Termin bearbeiten (${label})`)
    }

    if (all.includes('/shop/')) {
      await page.goto(`${BASE}/shop/`)
      await settle(page)
      const add = page.locator('[data-add]')
      for (let i = 0; i < Math.min(2, await add.count()); i++) await add.nth(i).click()
      await page.waitForTimeout(300)
      await axe(page, `/shop/ mit vollem Warenkorb (${label})`)
    }

    if (all.includes('/kontakt/')) {
      await page.goto(`${BASE}/kontakt/`)
      await settle(page)
      await page.fill('#name', 'Testperson')
      await page.fill('#email', 'test@example.org')
      await page.fill('#message', 'Hallo!')
      await page.check('#approval')
      await page.click('#contact button[type=submit]')
      await page.waitForTimeout(800)
      const msg = (await page.locator('[data-ok]').innerText()).trim()
      if (!msg) fail(`/kontakt/ (${label})`, 'nach dem Absenden erscheint keine Bestätigung')
      await axe(page, `/kontakt/ abgeschickt (${label})`)
    }
    await ctx.close()
  }

  // 4. Tastatur
  {
    const ctx = await browser.newContext({ viewport: { width: 390, height: 800 } })
    const page = await ctx.newPage()
    await page.goto(`${BASE}/`)
    await settle(page)

    await page.keyboard.press('Tab')
    const first = await focused(page)
    if (first !== 'Zum Inhalt springen') fail('Tastatur', `erster Tab-Halt ist „${first}“ statt „Zum Inhalt springen“`)
    else ok('Tastatur: Sprunglink ist der erste Tab-Halt')

    await page.click('#menu-toggle')
    await page.keyboard.press('Escape')
    const expanded = await page.getAttribute('#menu-toggle', 'aria-expanded')
    if (expanded !== 'false') fail('Tastatur', 'Escape schließt das Handy-Menü nicht')
    else ok('Tastatur: Escape schließt das Handy-Menü')

    const toggle = page.locator('[data-motion-toggle]').first()
    if (await toggle.count()) {
      await toggle.click()
      const state = await page.locator('.animate-marquee').first().evaluate(e => getComputedStyle(e).animationPlayState)
      if (state !== 'paused') fail('Laufschrift', 'lässt sich nicht anhalten (WCAG 2.2.2)')
      else ok('Laufschrift lässt sich anhalten')
    }
    await ctx.close()
  }
} finally {
  await browser.close()
}

// --- Ergebnis -------------------------------------------------------------------
const summary = [
  `## Barrierefreiheit (WCAG 2.2 AA)`,
  '',
  failures.length === 0
    ? `✅ Alle ${passed.length} Prüfungen bestanden.`
    : `❌ ${failures.length} Problem(e), ${passed.length} Prüfungen bestanden.`,
  '',
  ...(failures.length ? ['| Wo | Problem |', '|---|---|', ...failures.map(f => `| \`${f.where}\` | ${f.what.replace(/\|/g, '\\|')} |`)] : []),
].join('\n')
if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, summary + '\n')
console.log('\n' + summary)
process.exit(failures.length ? 1 : 0)
