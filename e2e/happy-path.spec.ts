import { expect, request, test, type Page } from '@playwright/test';

const api = process.env.GL_E2E_API ?? 'http://127.0.0.1:5080';

/** Every label the test touches, per UI language. */
const ui = {
  ar: {
    phone: 'رقم الموبايل', password: 'كلمة المرور', signIn: 'دخول', openShift: 'فتح وردية', openingCash: 'الفلوس اللي في الدرج دلوقتي',
    openShiftSubmit: 'افتح الوردية', start: 'ابدأ', checkout: 'الحساب', cash: 'كاش', confirm: 'تأكيد الحساب', shift: 'الوردية',
    closeShift: 'قفل الوردية', counted: 'عدّيت كام في الدرج؟', closeShiftSubmit: 'اقفل الوردية', done: 'تم', logout: 'تسجيل الخروج',
    reports: 'التقارير', back: 'رجوع', today: 'النهارده', one: '١٫٠٠ ج.م', zero: '٠٫٠٠ ج.م', dashboard: 'لوحة التحكم', staff: 'الموظفين',
  },
  en: {
    phone: 'Mobile number', password: 'Password', signIn: 'Sign in', openShift: 'Open shift', openingCash: 'Cash in the drawer now',
    openShiftSubmit: 'Open shift', start: 'Start', checkout: 'Checkout', cash: 'Cash', confirm: 'Confirm checkout', shift: 'Shift',
    closeShift: 'Close shift', counted: 'How much did you count?', closeShiftSubmit: 'Close shift', done: 'Done', logout: 'Sign out',
    reports: 'Reports', back: 'Back', today: 'Today', one: '1.00 EGP', zero: '0.00 EGP', dashboard: 'Dashboard', staff: 'Staff',
  },
} as const;

type Lang = keyof typeof ui;

function uniquePhone(prefix: string): string {
  // The fast-changing end of the clock plus noise: every run gets fresh numbers.
  const tail = (Date.now() % 1_000_000).toString().padStart(6, '0') + Math.floor(Math.random() * 100).toString().padStart(2, '0');
  return prefix + tail;
}

test('happy_path', async ({ page }, info) => {
  const lang = (info.project.metadata.lang ?? 'ar') as Lang;
  const t = ui[lang];
  let shot = 0;
  const snap = async (name: string) => {
    await page.waitForTimeout(400); // let animations settle
    await page.screenshot({ path: `screenshots/${lang}-${String(++shot).padStart(2, '0')}-${name}.png` });
  };

  // Arrange the shop through the API: owner, branch, one PS5 at 30 EGP/h, a cashier.
  const owner = { phone: uniquePhone('010'), password: 'Owner-pass-1' };
  const cashier = { phone: uniquePhone('012'), password: 'Cashier-pass-1' };
  const http = await request.newContext({ baseURL: api });
  const reg = await http.post('/api/v1/auth/register-shop', {
    data: { shopName: 'E2E Lounge', ownerName: 'Owner', phone: owner.phone, password: owner.password },
  });
  expect(reg.status()).toBe(201);
  const auth = { Authorization: `Bearer ${(await reg.json()).accessToken}` };
  const branch = await (await http.post('/api/v1/branches', { headers: auth, data: { name: 'Main' } })).json();
  const device = await (await http.post(`/api/v1/branches/${branch.id}/devices`, { headers: auth, data: { name: 'PS 1', kind: 'Ps5' } })).json();
  expect((await http.put(`/api/v1/devices/${device.id}/rates`, { headers: auth, data: { single: 30, multi: 45 } })).ok()).toBeTruthy();
  const staff = await http.post('/api/v1/staff', {
    headers: auth,
    data: { name: 'Cashier', phone: cashier.phone, password: cashier.password, role: 'Cashier', monthlySalary: 3000 },
  });
  expect(staff.status()).toBe(201);

  // Cashier signs in and lands on the floor.
  await page.goto(`/?lang=${lang}`);
  await signIn(page, t, cashier.phone, cashier.password);
  await expect(page.getByRole('button', { name: /PS 1/ })).toBeVisible();
  await snap('floor-no-shift');

  // Opens the shift with an empty drawer.
  await page.getByRole('button', { name: t.openShift }).first().click();
  await typeInto(page, t.openingCash, '0');
  await snap('open-shift');
  await page.getByRole('button', { name: t.openShiftSubmit }).click();
  await expect(page.getByRole('button', { name: t.openShift })).toHaveCount(0);

  // Starts a session and lets it run 3 real seconds: any positive rate bills exactly 1 EGP (ceiling rule).
  await page.getByRole('button', { name: /PS 1/ }).click();
  await snap('start-session');
  await page.getByRole('button', { name: t.start }).click();
  await page.waitForTimeout(3_000);
  await snap('floor-running');

  // Checks out in cash.
  await page.getByRole('button', { name: /PS 1/ }).click();
  await snap('session-actions');
  await page.getByRole('button', { name: t.checkout }).click();
  await expect(page.getByText(t.one).first()).toBeVisible();
  await typeInto(page, t.cash, '1');
  await snap('checkout');
  await page.getByRole('button', { name: t.confirm }).click();
  await expect(page.getByRole('button', { name: /PS 1/ })).toBeVisible();

  // Closes the shift: counted 1, expected 1, difference 0.
  await page.getByRole('button', { name: t.shift }).first().click();
  await snap('shift');
  await page.getByRole('button', { name: t.closeShift }).click();
  await typeInto(page, t.counted, '1');
  await page.getByRole('button', { name: t.closeShiftSubmit }).click();
  await expect(page.getByText(t.zero).first()).toBeVisible();
  await snap('shift-summary');
  await page.getByRole('button', { name: t.done }).click();
  await page.getByRole('button', { name: t.back }).first().click();

  // The owner sees today's revenue of 1 EGP.
  await page.getByRole('button', { name: t.logout }).first().click();
  await signIn(page, t, owner.phone, owner.password);
  await expect(page.getByText(t.dashboard).first()).toBeVisible();
  await snap('dashboard');
  await page.getByRole('button', { name: t.reports }).click();
  await page.getByRole('button', { name: t.today }).or(page.getByRole('checkbox', { name: t.today })).or(page.getByRole('radio', { name: t.today })).first().click();
  await expect(page.getByText(t.one).first()).toBeVisible();
  await snap('reports');
  await page.getByRole('button', { name: t.back }).first().click();
  await page.getByRole('button', { name: t.staff }).click();
  // Flutter may merge the row into one button label; match the name inside it.
  await expect(page.getByText('Cashier').or(page.getByRole('button', { name: /Cashier/ })).first()).toBeVisible();
  await snap('staff');
});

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

async function signIn(page: Page, t: (typeof ui)[Lang], phone: string, password: string) {
  await typeInto(page, t.phone, phone);
  await typeInto(page, t.password, password);
  await page.getByRole('button', { name: t.signIn }).click();
  await expect(page.getByRole('button', { name: t.signIn })).toHaveCount(0);
  // Security: the password must not linger in the page's DOM once signed in. Flutter removes the input a few frames
  // after the route changes, so give it a moment instead of racing it.
  await expect
    .poll(() => page.evaluate((p) => Array.from(document.querySelectorAll('input')).some((e) => e.value === p), password), {
      message: 'password left in a DOM input after sign-in',
      timeout: 2000,
    })
    .toBe(false);
}
