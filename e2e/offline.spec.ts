import { expect, request, test, type Page } from '@playwright/test';

const api = process.env.GL_E2E_API ?? 'http://127.0.0.1:5080';

const ui = {
  ar: {
    phone: 'رقم الموبايل', password: 'كلمة المرور', signIn: 'دخول', openShift: 'فتح وردية', openingCash: 'الفلوس اللي في الدرج دلوقتي',
    openShiftSubmit: 'افتح الوردية', start: 'ابدأ', addItems: 'إضافة طلبات', checkout: 'الحساب', cash: 'كاش', confirm: 'تأكيد الحساب',
    offline: /مفيش اتصال/, total: '١٦٫٠٠ ج.م', shiftOpen: /الوردية مفتوحة/,
  },
  en: {
    phone: 'Mobile number', password: 'Password', signIn: 'Sign in', openShift: 'Open shift', openingCash: 'Cash in the drawer now',
    openShiftSubmit: 'Open shift', start: 'Start', addItems: 'Add items', checkout: 'Checkout', cash: 'Cash', confirm: 'Confirm checkout',
    offline: /Offline|No connection/, total: '16.00 EGP', shiftOpen: /Shift open/,
  },
} as const;

type Lang = keyof typeof ui;

function uniquePhone(prefix: string): string {
  const tail = (Date.now() % 1_000_000).toString().padStart(6, '0') + Math.floor(Math.random() * 100).toString().padStart(2, '0');
  return prefix + tail;
}

test('a_session_run_offline_reaches_the_server_with_equal_totals', async ({ page, context }, info) => {
  const lang = (info.project.metadata.lang ?? 'ar') as Lang;
  const t = ui[lang];

  // The owner arranges the shop through the API: PS 1 at 30 EGP/h, Cola at 15, a cashier.
  const owner = { phone: uniquePhone('010'), password: 'Owner-pass-1' };
  const cashier = { phone: uniquePhone('012'), password: 'Cashier-pass-1' };
  const http = await request.newContext({ baseURL: api });
  const reg = await http.post('/api/v1/auth/register-shop', {
    data: { shopName: 'Offline Lounge', ownerName: 'Owner', phone: owner.phone, password: owner.password },
  });
  expect(reg.status()).toBe(201);
  const auth = { Authorization: `Bearer ${(await reg.json()).accessToken}` };
  const branch = await (await http.post('/api/v1/branches', { headers: auth, data: { name: 'Main' } })).json();
  const device = await (await http.post(`/api/v1/branches/${branch.id}/devices`, { headers: auth, data: { name: 'PS 1', kind: 'Ps5' } })).json();
  expect((await http.put(`/api/v1/devices/${device.id}/rates`, { headers: auth, data: { single: 30, multi: 45 } })).ok()).toBeTruthy();
  expect((await http.post('/api/v1/products', { headers: auth, data: { name: 'Cola', price: 15, category: 'Drinks' } })).status()).toBe(201);
  const staff = await http.post('/api/v1/staff', {
    headers: auth,
    data: { name: 'Cashier', phone: cashier.phone, password: cashier.password, role: 'Cashier', monthlySalary: 3000 },
  });
  expect(staff.status()).toBe(201);

  // Online: sign in and open the shift.
  await page.goto(`/?lang=${lang}`);
  await typeInto(page, t.phone, cashier.phone);
  await typeInto(page, t.password, cashier.password);
  await page.getByRole('button', { name: t.signIn }).click();
  await page.getByRole('button', { name: t.openShift }).first().click();
  await typeInto(page, t.openingCash, '0');
  await page.getByRole('button', { name: t.openShiftSubmit }).click();
  // The sheet hides the floor from the accessibility tree; wait for the bar the server's answer brings.
  await expect(page.getByRole('button', { name: t.shiftOpen })).toBeVisible();

  // The cable is pulled.
  await context.setOffline(true);

  await page.getByRole('button', { name: /PS 1/ }).click();
  await page.getByRole('button', { name: t.start }).click();
  await expect(page.getByText(t.offline).first()).toBeVisible({ timeout: 30_000 });
  await page.waitForTimeout(2_000);

  await page.getByRole('button', { name: /PS 1/ }).click();
  await page.getByRole('button', { name: t.addItems }).click();
  await page.getByRole('button', { name: /Cola/ }).first().click();
  await page.waitForTimeout(500);
  await page.keyboard.press('Escape');

  await page.getByRole('button', { name: /PS 1/ }).click();
  await page.getByRole('button', { name: t.checkout }).click();
  await expect(page.getByText(t.total).first()).toBeVisible();
  await typeInto(page, t.cash, '16');
  await page.getByRole('button', { name: t.confirm }).click();
  await expect(page.getByRole('button', { name: /PS 1/ })).toBeVisible();
  await expect(page.getByText(t.offline).first()).toBeVisible();
  await page.screenshot({ path: `screenshots/${lang}-offline.png` });

  // The server has seen none of it yet.
  const drawer = async () => (await (await http.get(`/api/v1/branches/${branch.id}/shifts/current`, { headers: auth })).json()).expectedCash;
  expect(await drawer()).toBe(0);

  // The cable is back: the queue goes out on the next tick and the bar clears.
  await context.setOffline(false);
  await expect(page.getByText(t.offline)).toHaveCount(0, { timeout: 30_000 });
  await expect.poll(drawer, { timeout: 30_000 }).toBe(16);
  const floor = await (await http.get(`/api/v1/branches/${branch.id}/floor`, { headers: auth })).json();
  expect(floor.devices[0].status).toBe('Available');
  await page.screenshot({ path: `screenshots/${lang}-online-again.png` });
});

/** Click, then type key by key; Flutter can lose the first keys right after focus, so compare and retype. */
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
