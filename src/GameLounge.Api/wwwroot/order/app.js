// Customer order page. Plain JS, no framework. Every API string goes in through textContent.
(function () {
  'use strict';

  var API = '/api/public/v1/o/';
  var POLL_MS = 5000;
  var POLL_MAX_MS = 60000;
  var MAX_LINE_QTY = 10;
  var MAX_UNITS = 20;
  var MAX_LINES = 20;
  var NOTE_MAX = 140;

  var REJECT_KEYS = {
    outOfStock: 'orderPageRejectOutOfStock',
    wrongOrder: 'orderPageRejectWrongOrder',
    duplicate: 'orderPageRejectDuplicate',
    other: 'orderPageRejectOther',
  };
  var STATUS_KEYS = {
    Pending: 'orderPageStatusPending',
    Accepted: 'orderPageStatusAccepted',
    Rejected: 'orderPageStatusRejected',
    Cancelled: 'orderPageStatusCancelled',
  };

  var lang = /^en/i.test(navigator.language || '') ? 'en' : 'ar';
  var code = decodeSegment(location.pathname.split('/')[2] || '');
  var storeKey = 'gl-order:' + code;
  var root = document.getElementById('app');
  var strings = {};
  var money = new Intl.NumberFormat(lang === 'ar' ? 'ar-EG' : 'en', { minimumFractionDigits: 2 });

  var state = {
    menu: null,
    cart: {}, // productId -> quantity
    note: '',
    attemptId: null, // one id per order attempt, reused on retry
    sending: false,
    order: null,
    cancelling: false,
    notice: null, // { key, kind }
  };
  var pollTimer = null;
  var pollDelay = POLL_MS;
  var menuView = null; // refs of the open menu, updated in place so the note keeps focus

  // --- Helpers ---
  function decodeSegment(s) {
    try { return decodeURIComponent(s); } catch (e) { return ''; }
  }

  function t(key, vars) {
    var text = strings[key] || key;
    if (vars) {
      Object.keys(vars).forEach(function (k) { text = text.split('{' + k + '}').join(vars[k]); });
    }
    return text;
  }

  // A string with one {name} slot, the value isolated so mixed-direction text cannot reorder around it.
  function withSlot(key, name, value) {
    var parts = t(key).split('{' + name + '}');
    var frag = document.createDocumentFragment();
    frag.appendChild(document.createTextNode(parts[0]));
    if (parts.length > 1) {
      frag.appendChild(el('bdi', null, value));
      frag.appendChild(document.createTextNode(parts.slice(1).join('{' + name + '}')));
    }
    return frag;
  }

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined && text !== null) e.textContent = text;
    return e;
  }

  function piasters(price) { return Math.round(price * 100); }

  function fmt(piasterAmount) {
    return money.format(piasterAmount / 100) + ' ' + t('orderPageCurrency');
  }

  function newId() {
    if (crypto.randomUUID) return crypto.randomUUID();
    var b = crypto.getRandomValues(new Uint8Array(16));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    var h = Array.prototype.map.call(b, function (x) { return ('0' + x.toString(16)).slice(-2); }).join('');
    return h.slice(0, 8) + '-' + h.slice(8, 12) + '-' + h.slice(12, 16) + '-' + h.slice(16, 20) + '-' + h.slice(20);
  }

  function store(id) {
    try { if (id) sessionStorage.setItem(storeKey, id); else sessionStorage.removeItem(storeKey); } catch (e) { /* private mode */ }
  }

  function stored() {
    try { return sessionStorage.getItem(storeKey); } catch (e) { return null; }
  }

  // status 0 = the request never got an answer
  function api(method, path, body) {
    var init = { method: method, headers: {} };
    if (body !== undefined) {
      init.headers['Content-Type'] = 'application/json';
      init.body = JSON.stringify(body);
    }
    return fetch(API + encodeURIComponent(code) + path, init).then(function (res) {
      return res.text().then(function (text) {
        var data = null;
        try { data = text ? JSON.parse(text) : null; } catch (e) { /* not JSON */ }
        return { status: res.status, data: data };
      });
    }, function () { return { status: 0, data: null }; }).catch(function () { return { status: 0, data: null }; });
  }

  function orderPath(id) { return '/orders/' + encodeURIComponent(id); }

  function problemCode(r) { return r.data && typeof r.data.code === 'string' ? r.data.code : null; }

  // --- Shared pieces ---
  function header() {
    var head = el('header', 'head');
    head.appendChild(el('p', 'shop', state.menu.shopName));
    var title = el('h1', 'device');
    title.appendChild(withSlot('orderPageOrderingFor', 'device', state.menu.deviceName));
    head.appendChild(title);
    return head;
  }

  function messageBox(key, kind) {
    var box = el('p', 'msg' + (kind ? ' ' + kind : ''), t(key));
    box.setAttribute('role', kind === 'error' ? 'alert' : 'status');
    return box;
  }

  function show() {
    root.replaceChildren.apply(root, arguments);
  }

  // --- Load ---
  function loadStrings() {
    return fetch('/order/strings.json').then(function (r) { return r.json(); })
      .then(function (all) { strings = all[lang] || {}; }, function () { strings = {}; });
  }

  function load() {
    return api('GET', '/menu').then(function (r) {
      if (r.status === 404) return renderInvalid();
      if (r.status !== 200 || !r.data) return renderFatal('orderPageError');
      state.menu = r.data;
      document.title = r.data.shopName;
      var id = stored();
      if (!id) return renderStart();
      return api('GET', orderPath(id)).then(function (o) {
        if (o.status === 200) return showOrder(o.data);
        if (o.status === 404) store(null); // the send never reached the server
        return renderStart();
      });
    });
  }

  function renderStart() {
    if (state.menu.orderingOpen) renderMenu(); else renderClosed(state.menu.closedReason);
  }

  // --- Invalid / closed / fatal ---
  function renderInvalid() {
    var box = el('div', 'state');
    box.appendChild(messageBox('orderPageInvalidCode', 'error'));
    show(box);
  }

  function renderFatal(key) {
    var box = el('div', 'state');
    box.appendChild(messageBox(key, 'error'));
    show(box);
  }

  function renderClosed(reason) {
    var box = el('div', 'state');
    var key = reason === 'paused' ? 'orderPageClosedPaused' : reason === 'tillAway' ? 'orderPageTillAway' : 'orderPageClosedNoSession';
    box.appendChild(messageBox(key, 'warn'));
    show(header(), box);
  }

  // --- Menu ---
  function units() {
    return Object.keys(state.cart).reduce(function (n, id) { return n + state.cart[id]; }, 0);
  }

  function cartTotal() {
    return state.menu.products.reduce(function (sum, p) {
      return sum + piasters(p.price) * (state.cart[p.id] || 0);
    }, 0);
  }

  function renderMenu() {
    var view = { qty: {}, minus: {}, plus: {} };
    var menu = el('section', 'menu');
    var lastCategory;
    state.menu.products.forEach(function (p) {
      if (p.category !== lastCategory) {
        lastCategory = p.category;
        if (p.category) menu.appendChild(el('h2', 'cat', p.category));
      }
      menu.appendChild(productRow(p, view));
    });

    var bar = el('div', 'bar');
    var note = el('textarea', 'note');
    note.rows = 1;
    note.maxLength = NOTE_MAX;
    note.placeholder = t('orderPageNoteHint');
    note.value = state.note;
    note.addEventListener('input', function () { state.note = note.value; });
    var send = el('button', 'btn');
    send.type = 'button';
    send.addEventListener('click', sendOrder);
    var notice = el('div');
    bar.append(note, send);

    view.notice = notice;
    view.send = send;
    menuView = view;
    show(header(), notice, menu, bar);
    updateMenu();
  }

  function productRow(p, view) {
    var row = el('div', 'item');
    var info = el('div', 'item-info');
    info.appendChild(el('div', 'item-name', p.name));
    info.appendChild(el('div', 'item-price', fmt(piasters(p.price))));

    var minus = el('button', 'step', '−');
    minus.type = 'button';
    minus.addEventListener('click', function () { changeQty(p.id, -1); });
    var qty = el('span', 'qty');
    var plus = el('button', 'step plus', '+');
    plus.type = 'button';
    plus.addEventListener('click', function () { changeQty(p.id, 1); });
    var stepper = el('div', 'stepper');
    stepper.append(minus, qty, plus);

    view.qty[p.id] = qty;
    view.minus[p.id] = minus;
    view.plus[p.id] = plus;
    row.append(info, stepper);
    return row;
  }

  function changeQty(id, delta) {
    var next = (state.cart[id] || 0) + delta;
    if (next < 0 || next > MAX_LINE_QTY || (delta > 0 && units() >= MAX_UNITS)) return;
    if (next === 0) delete state.cart[id]; else state.cart[id] = next;
    state.notice = null;
    updateMenu();
  }

  function updateMenu() {
    var v = menuView;
    var lines = Object.keys(state.cart).length;
    var full = units() >= MAX_UNITS;
    state.menu.products.forEach(function (p) {
      var q = state.cart[p.id] || 0;
      v.qty[p.id].textContent = new Intl.NumberFormat(lang === 'ar' ? 'ar-EG' : 'en').format(q);
      v.minus[p.id].disabled = q === 0 || state.sending;
      v.plus[p.id].disabled = q >= MAX_LINE_QTY || full || (q === 0 && lines >= MAX_LINES) || state.sending;
    });
    v.send.replaceChildren(withSlot('orderPageSend', 'total', fmt(cartTotal())));
    v.send.disabled = state.sending || units() === 0;
    var n = state.notice;
    v.notice.replaceChildren();
    if (n) v.notice.appendChild(messageBox(n.key, n.kind));
  }

  // --- Send ---
  function sendOrder() {
    if (state.sending || units() === 0) return;
    state.sending = true;
    state.notice = null;
    if (!state.attemptId) state.attemptId = newId();
    var attempt = state.attemptId;
    store(attempt); // a reload after this point finds the order, if it got through
    updateMenu();
    var note = state.note.trim();
    var body = {
      orderId: attempt,
      lines: Object.keys(state.cart).map(function (id) { return { productId: id, quantity: state.cart[id] }; }),
      note: note || null,
    };
    api('POST', '/orders', body).then(function (r) {
      state.sending = false;
      if (r.status === 200 || r.status === 201) {
        state.cart = {};
        state.note = '';
        state.attemptId = null;
        return showOrder(r.data);
      }
      sendFailed(r);
    });
  }

  function sendFailed(r) {
    var c = r.status === 409 ? problemCode(r) : null;
    if (c === 'noSession' || c === 'paused' || c === 'tillAway') {
      state.menu.orderingOpen = false;
      state.menu.closedReason = c;
      state.attemptId = null;
      store(null);
      return renderClosed(c);
    }
    if (r.status === 404) return renderInvalid();
    // The attempt id stays, so a retry cannot create a second order.
    state.notice = { key: c === 'tooManyPending' || r.status === 429 ? 'orderPageTooMany' : 'orderPageError', kind: 'error' };
    updateMenu();
  }

  // --- Status ---
  function showOrder(order) {
    state.order = order;
    state.notice = null;
    store(order.id);
    pollDelay = POLL_MS;
    renderStatus();
    schedulePoll();
  }

  function renderStatus() {
    var o = state.order;
    var pending = o.status === 'Pending';
    var box = el('section', 'order');
    var badge = el('span', 'badge ' + o.status.toLowerCase(), t(STATUS_KEYS[o.status] || 'orderPageError'));
    badge.setAttribute('role', 'status');
    box.appendChild(badge);
    if (o.status === 'Rejected' && o.rejectReason) {
      box.appendChild(el('p', 'reason', t(REJECT_KEYS[o.rejectReason] || 'orderPageRejectOther')));
    }

    var list = el('ul', 'lines');
    o.lines.forEach(function (l) {
      var li = el('li', 'line');
      li.appendChild(el('span', null, l.name + ' × ' + new Intl.NumberFormat(lang === 'ar' ? 'ar-EG' : 'en').format(l.quantity)));
      li.appendChild(el('span', null, fmt(piasters(l.unitPrice) * l.quantity)));
      list.appendChild(li);
    });
    box.appendChild(list);

    var total = el('div', 'total');
    total.appendChild(el('bdi', null, fmt(piasters(o.total))));
    box.appendChild(total);

    if (state.notice) box.appendChild(messageBox(state.notice.key, state.notice.kind));

    if (pending) {
      var cancel = el('button', 'btn ghost', t('orderPageCancel'));
      cancel.type = 'button';
      cancel.disabled = state.cancelling;
      cancel.addEventListener('click', cancelOrder);
      box.appendChild(cancel);
    } else {
      var again = el('button', 'btn', t('orderPageOrderAgain'));
      again.type = 'button';
      again.addEventListener('click', orderAgain);
      box.appendChild(again);
    }
    show(header(), box);
  }

  function schedulePoll() {
    clearTimeout(pollTimer);
    if (state.order && state.order.status === 'Pending') pollTimer = setTimeout(poll, pollDelay);
  }

  function poll() {
    var id = state.order && state.order.id;
    if (!id) return;
    api('GET', orderPath(id)).then(function (r) {
      if (!state.order || state.order.id !== id) return; // the player moved on
      var before = state.order.status + (state.notice ? state.notice.key : '');
      if (r.status === 200) {
        pollDelay = POLL_MS;
        state.notice = null;
        state.order = r.data;
      } else if (r.status === 404) {
        // The order or its code is gone: stop asking.
        clearTimeout(pollTimer);
        return renderInvalid();
      } else if (r.status === 429) {
        pollDelay = Math.min(pollDelay * 2, POLL_MAX_MS);
        state.notice = { key: 'orderPageTooMany', kind: 'warn' };
      }
      if (before !== state.order.status + (state.notice ? state.notice.key : '')) renderStatus();
      schedulePoll();
    });
  }

  function cancelOrder() {
    var id = state.order.id;
    if (state.cancelling) return;
    state.cancelling = true;
    renderStatus();
    api('POST', orderPath(id) + '/cancel').then(function (r) {
      state.cancelling = false;
      if (r.status === 200) return showOrder(r.data);
      // 409 notPending: the cashier decided first. Show the real status, plus the error.
      return api('GET', orderPath(id)).then(function (o) {
        if (o.status === 200) state.order = o.data;
        state.notice = { key: r.status === 429 ? 'orderPageTooMany' : 'orderPageError', kind: 'error' };
        renderStatus();
        schedulePoll();
      });
    });
  }

  function orderAgain() {
    clearTimeout(pollTimer);
    state.order = null;
    state.notice = null;
    state.attemptId = null;
    store(null);
    // The session may have ended meanwhile: ask again.
    load();
  }

  // --- Start ---
  document.documentElement.lang = lang;
  document.documentElement.dir = lang === 'ar' ? 'rtl' : 'ltr';
  loadStrings().then(load);
})();
