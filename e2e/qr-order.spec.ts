import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { expect, request, test, type APIRequestContext, type Browser, type Page } from '@playwright/test';

const api = process.env.GL_E2E_API ?? 'http://127.0.0.1:5080';
const shots = process.env.GL_E2E_SHOTS ?? 'screenshots';

/** The customer page's own strings, read from the file the page serves. */
const pageStrings = JSON.parse(
  readFileSync(join(__dirname, '../src/GameLounge.Api/wwwroot/order/strings.json'), 'utf8'),
) as Record<'ar' | 'en', Record<string, string>>;

/** Every till label the tests touch, per UI language. */
const ui = {
  ar: {
    phone: 'رقم الموبايل', password: 'كلمة المرور', signIn: 'دخول', openShift: 'فتح وردية', openingCash: 'الفلوس اللي في الدرج دلوقتي',
    openShiftSubmit: 'افتح الوردية', start: 'ابدأ', checkout: 'الحساب', logout: 'تسجيل الخروج', reports: 'التقارير', today: 'النهارده',
    back: 'رجوع', accept: 'قبول', reject: 'رفض', outOfStock: 'خلص من عندنا', removed: 'المحذوفات', rejectedOrder: 'طلب مرفوض',
    onePending: /^الطلبات\s+طلب واحد معلّق/, noPending: /^الطلبات\s+مفيش طلبات معلّقة/, items: '٣٠٫٠٠ ج.م', totalLabel: 'الإجمالي',
  },
  en: {
    phone: 'Mobile number', password: 'Password', signIn: 'Sign in', openShift: 'Open shift', openingCash: 'Cash in the drawer now',
    openShiftSubmit: 'Open shift', start: 'Start', checkout: 'Checkout', logout: 'Sign out', reports: 'Reports', today: 'Today',
    back: 'Back', accept: 'Accept', reject: 'Reject', outOfStock: 'Out of stock', removed: 'Removed items', rejectedOrder: 'Order rejected',
    onePending: /^Orders\s+1 pending order/, noPending: /^Orders\s+No pending orders/, items: '30.00 EGP', totalLabel: 'Total',
  },
} as const;

type Lang = keyof typeof ui;

function uniquePhone(prefix: string): string {
  const tail = (Date.now() % 1_000_000).toString().padStart(6, '0') + Math.floor(Math.random() * 100).toString().padStart(2, '0');
  return prefix + tail;
}

type Shop = { http: APIRequestContext; ownerAuth: { Authorization: string }; owner: Cred; cashier: Cred; branchId: string; deviceId: string; code: string };
type Cred = { phone: string; password: string };

/** Owner side through the API: shop, branch, one PS 1 at 30 EGP/h, a 15 EGP product, a cashier, the device's order code. */
async function arrangeShop(): Promise<Shop> {
  const owner = { phone: uniquePhone('010'), password: 'Owner-pass-1' };
  const cashier = { phone: uniquePhone('012'), password: 'Cashier-pass-1' };
  const http = await request.newContext({ baseURL: api });
  const reg = await http.post('/api/v1/auth/register-shop', {
    data: { shopName: 'QR Lounge', ownerName: 'Owner', phone: owner.phone, password: owner.password },
  });
  expect(reg.status()).toBe(201);
  const ownerAuth = { Authorization: `Bearer ${(await reg.json()).accessToken}` };
  const branch = await (await http.post('/api/v1/branches', { headers: ownerAuth, data: { name: 'Main' } })).json();
  const device = await (await http.post(`/api/v1/branches/${branch.id}/devices`, { headers: ownerAuth, data: { name: 'PS 1', kind: 'Ps5' } })).json();
  expect((await http.put(`/api/v1/devices/${device.id}/rates`, { headers: ownerAuth, data: { single: 30, multi: 45 } })).ok()).toBeTruthy();
  expect((await http.post('/api/v1/products', { headers: ownerAuth, data: { name: 'Cola', price: 15, category: 'Drinks' } })).status()).toBe(201);
  const staff = await http.post('/api/v1/staff', {
    headers: ownerAuth,
    data: { name: 'Cashier', phone: cashier.phone, password: cashier.password, role: 'Cashier', monthlySalary: 3000 },
  });
  expect(staff.status()).toBe(201);
  const issued = await http.post(`/api/v1/devices/${device.id}/order-code`, { headers: ownerAuth });
  expect(issued.ok()).toBeTruthy();
  return { http, ownerAuth, owner, cashier, branchId: branch.id, deviceId: device.id, code: (await issued.json()).code };
}

/** The cashier signs in, opens a shift and starts PS 1, so the device accepts orders. */
async function cashierStartsDevice(page: Page, lang: Lang, shop: Shop) {
  const t = ui[lang];
  await page.goto(`/?lang=${lang}`);
  await signIn(page, t, shop.cashier);
  await page.getByRole('button', { name: t.openShift }).first().click();
  await typeInto(page, t.openingCash, '0');
  await page.getByRole('button', { name: t.openShiftSubmit }).click();
  await expect(page.getByRole('button', { name: t.openShift })).toHaveCount(0);
  await page.getByRole('button', { name: /PS 1/ }).click();
  await page.getByRole('button', { name: t.start }).click();
  await expect(page.getByRole('button', { name: /PS 1/ })).toBeVisible();
}

/** A phone: 375 px wide, the language the page picks from navigator.language. */
async function openPlayerPage(browser: Browser, lang: Lang, code: string) {
  const context = await browser.newContext({ locale: lang, viewport: { width: 375, height: 812 }, deviceScaleFactor: 2 });
  const page = await context.newPage();
  await page.goto(`${api}/o/${code}`);
  return { context, page };
}

/** Two Colas (one product, quantity 2): the send button then shows 30 EGP. */
async function playerOrdersTwoColas(player: Page, lang: Lang) {
  const row = player.locator('.item', { hasText: 'Cola' });
  await expect(row).toBeVisible();
  await row.locator('.plus').click();
  await row.locator('.plus').click();
  await expect(player.locator('.btn').first()).toBeEnabled();
  await snap(player, lang, 'player-menu');
}

async function snap(page: Page, lang: Lang, name: string) {
  await page.waitForTimeout(400); // let animations settle
  await page.screenshot({ path: `${shots}/${lang}-${name}.png` });
}

test('qr_order_reaches_the_till_and_the_bill', async ({ page, browser }, info) => {
  const lang = (info.project.metadata.lang ?? 'ar') as Lang;
  const t = ui[lang];
  const p = pageStrings[lang];
  const shop = await arrangeShop();
  await cashierStartsDevice(page, lang, shop);
  await snap(page, lang, 'till-floor-running');

  const { context, page: player } = await openPlayerPage(browser, lang, shop.code);
  try {
    await playerOrdersTwoColas(player, lang);

    // Warm up the realtime path (first-request costs) before the measured part.
    await http_get(shop, `/api/public/v1/o/${shop.code}/menu`);

    // The budget: from the click on "send" to the badge on the till.
    const badge = page.getByRole('button', { name: t.onePending });
    const sentAt = Date.now();
    await player.locator('.btn').first().click();
    await expect(badge).toBeVisible({ timeout: 2000 });
    const elapsed = Date.now() - sentAt;
    info.annotations.push({ type: 'badge-after-send-ms', description: String(elapsed) });
    console.log(`[${lang}] badge visible ${elapsed} ms after the send click`);
    await snap(page, lang, 'till-badge');

    await expect(player.getByText(p.orderPageStatusPending)).toBeVisible();
    await snap(player, lang, 'player-pending');

    // Cashier accepts from the orders panel.
    await badge.click();
    const card = page.getByRole('group', { name: /Cola/ });
    await expect(card).toBeVisible();
    await snap(page, lang, 'till-orders-panel');
    await card.getByRole('button', { name: t.accept, exact: true }).click();
    await expect(card).toHaveCount(0);

    // The player's page follows (it polls every 5 s).
    await expect(player.getByText(p.orderPageStatusAccepted)).toBeVisible({ timeout: 15_000 });
    await snap(player, lang, 'player-accepted');

    // The bill: the items are exactly 2 x 15 EGP of Cola; the total adds play time (at least the 1 EGP minimum,
    // more the longer the test took), so it is only checked to be at least the items.
    await page.keyboard.press('Escape');
    await page.getByRole('button', { name: /PS 1/ }).click();
    await page.getByRole('button', { name: t.checkout }).click();
    await expect(page.getByText(t.items).first()).toBeVisible();
    expect(await moneyAfter(page, t.totalLabel)).toBeGreaterThanOrEqual(30);
    await snap(page, lang, 'till-checkout');
  } finally {
    await context.close();
    await shop.http.dispose();
  }
});

test('rejected_order_shows_reason_to_player_and_owner', async ({ page, browser }, info) => {
  const lang = (info.project.metadata.lang ?? 'ar') as Lang;
  const t = ui[lang];
  const p = pageStrings[lang];
  const shop = await arrangeShop();
  await cashierStartsDevice(page, lang, shop);

  const { context, page: player } = await openPlayerPage(browser, lang, shop.code);
  try {
    await playerOrdersTwoColas(player, lang);
    await player.locator('.btn').first().click();
    const badge = page.getByRole('button', { name: t.onePending });
    await expect(badge).toBeVisible({ timeout: 5000 });

    // Cashier rejects: out of stock.
    await badge.click();
    await page.getByRole('group', { name: /Cola/ }).getByRole('button', { name: t.reject, exact: true }).click();
    await page.getByRole('checkbox', { name: t.outOfStock }).click();
    await snap(page, lang, 'till-reject-sheet');
    await page.getByRole('button', { name: t.reject, exact: true }).last().click();
    await expect(page.getByRole('group', { name: /Cola/ })).toHaveCount(0);

    // The player sees the reason.
    await expect(player.getByText(p.orderPageStatusRejected)).toBeVisible({ timeout: 15_000 });
    await expect(player.getByText(p.orderPageRejectOutOfStock)).toBeVisible();
    await snap(player, lang, 'player-rejected');

    // The owner's removed-items report lists the rejected order (API, then the screen). The server filters by its
    // own date, which can differ from the runner's near midnight or across time zones: ask for yesterday to tomorrow.
    const day = (offset: number) => new Date(Date.now() + offset * 86_400_000).toISOString().slice(0, 10);
    const report = await (await shop.http.get(`/api/v1/reports/voids?from=${day(-1)}&to=${day(1)}`, { headers: shop.ownerAuth })).json();
    expect(report.rejectedOrders).toBe(1);
    expect(report.rows[0].items).toEqual([{ name: 'Cola', quantity: 2 }]);

    await page.keyboard.press('Escape');
    await page.getByRole('button', { name: t.logout }).first().click();
    await signIn(page, t, shop.owner);
    await page.getByRole('button', { name: t.reports }).click();
    await page.getByRole('button', { name: t.today }).or(page.getByRole('checkbox', { name: t.today })).or(page.getByRole('radio', { name: t.today })).first().click();
    await page.getByRole('tab', { name: t.removed }).click();
    await expect(page.getByText(t.rejectedOrder).first()).toBeVisible();
    await expect(page.getByText(new RegExp(t.outOfStock)).first()).toBeVisible();
    await snap(page, lang, 'owner-voids');
  } finally {
    await context.close();
    await shop.http.dispose();
  }
});

/** The amount (in EGP) printed right after [label] in the page's accessibility tree; digits may be Arabic-Indic. */
async function moneyAfter(page: Page, label: string): Promise<number> {
  const text = (await page.locator('flt-semantics').allInnerTexts()).join('\n');
  const m = new RegExp(`${label}\\s+([0-9٠-٩]+(?:[.٫][0-9٠-٩]+)?)`).exec(text);
  expect(m, `no amount after "${label}" in ${JSON.stringify(text)}`).not.toBeNull();
  const latin = m![1].replace(/[٠-٩]/g, (d) => String('٠١٢٣٤٥٦٧٨٩'.indexOf(d))).replace('٫', '.');
  return Number(latin);
}

async function http_get(shop: Shop, path: string) {
  expect((await shop.http.get(path)).ok()).toBeTruthy();
}

/**
 * Click, then type key by key: Flutter's text input follows real keystrokes even while the screen rebuilds.
 * Flutter attaches its key listeners a moment after focus, so the first keys can be lost: compare and retype.
 */
async function typeInto(page: Page, label: string, text: string) {
  const box = page.getByRole('textbox', { name: label });
  for (let attempt = 1; ; attempt++) {
    await box.click();
    await page.waitForTimeout(150);
    await page.keyboard.press('ControlOrMeta+a');
    await page.keyboard.press('Backspace');
    await page.keyboard.type(text, { delay: 25 });
    if ((await box.inputValue().catch(() => '')) === text || attempt === 3) break;
  }
  await expect(box).toHaveValue(text);
}

async function signIn(page: Page, t: (typeof ui)[Lang], who: Cred) {
  await typeInto(page, t.phone, who.phone);
  await typeInto(page, t.password, who.password);
  await page.getByRole('button', { name: t.signIn }).click();
  await expect(page.getByRole('button', { name: t.signIn })).toHaveCount(0);
}
