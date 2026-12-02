const state = {
    isOpen: false,
    config: {
        brandName: 'ALLIN BANKING',
        brandSubtitle: 'โปรดระวังมิจฉาชีพ เช็คให้ดีก่อนทำการโอนเงินทุกครั้ง',
        currency: '$',
        quickAmounts: [5000, 10000, 50000],
        pin: { Enabled: true, Length: 4, RequireOnOpen: true, RequireOnTransfer: true },
        transfer: { MinAmount: 1, MaxAmount: 50000000, FeePercent: 0 }
    },
    data: {
        name: '',
        serverId: 0,
        phoneNumber: '',
        avatarUrl: '',
        bank: 0,
        cash: 0,
        hasPin: false,
        transactions: [],
        quickContacts: []
    },
    activeTab: 'home',
    txMode: 'deposit',       // deposit | withdraw | transfer
    targetMode: 'id',        // id | phone
    historyFilter: 'all',    // all | deposit | withdraw | transfer
    historySearch: '',
    pinModal: {
        active: false,
        purpose: 'unlock',   // unlock | setup | transfer
        buffer: '',
        pendingAction: null
    },
    lookupTimer: null,
    submitting: false
};

const el = (id) => document.getElementById(id);

function nuiPost(event, payload = {}) {
    return fetch(`https://${GetParentResourceName()}/${event}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(payload)
    }).then((r) => r.json()).catch(() => ({ ok: false }));
}

function formatMoney(num) {
    const val = Math.floor(Number(num) || 0);
    return `${state.config.currency} ${val.toLocaleString('en-US')}`;
}

function animateNumber(node, fromVal, toVal) {
    const start = performance.now();
    const duration = 380;
    const diff = toVal - fromVal;
    if (diff === 0) {
        node.textContent = formatMoney(toVal);
        return;
    }
    function frame(now) {
        const p = Math.min((now - start) / duration, 1);
        const eased = 1 - Math.pow(1 - p, 3);
        node.textContent = formatMoney(Math.round(fromVal + diff * eased));
        if (p < 1) requestAnimationFrame(frame);
    }
    requestAnimationFrame(frame);
}

function renderDashboard(prevBank = state.data.bank, prevCash = state.data.cash) {
    const d = state.data;
    el('brand-name').textContent = state.config.brandName || 'ALLIN BANKING';
    el('brand-subtitle').textContent = state.config.brandSubtitle || '';
    el('player-name').textContent = d.name || 'ผู้ใช้งาน';
    el('player-id').textContent = `ID ${d.serverId || '-'}`;

    const phoneChip = el('player-phone');
    if (d.phoneNumber) {
        phoneChip.textContent = `โทร ${d.phoneNumber}`;
        phoneChip.classList.remove('hidden');
    } else {
        phoneChip.classList.add('hidden');
    }

    const avatarImg = el('avatar-img');
    const avatarFallback = el('avatar-fallback');
    if (d.avatarUrl) {
        avatarImg.src = d.avatarUrl;
        avatarImg.classList.remove('hidden');
        avatarFallback.classList.add('hidden');
    } else {
        avatarImg.classList.add('hidden');
        avatarFallback.classList.remove('hidden');
        avatarFallback.textContent = (d.name || 'A').trim().charAt(0).toUpperCase();
    }

    animateNumber(el('bank-balance'), prevBank, d.bank || 0);
    animateNumber(el('cash-balance'), prevCash, d.cash || 0);

    // Quick amounts
    const quickWrap = el('quick-amounts');
    quickWrap.innerHTML = '';
    (state.config.quickAmounts || [5000, 10000, 50000]).forEach((amt) => {
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'quick-btn';
        btn.textContent = Number(amt).toLocaleString('en-US');
        btn.onclick = () => {
            el('amount-input').value = amt;
        };
        quickWrap.appendChild(btn);
    });
    const allBtn = document.createElement('button');
    allBtn.type = 'button';
    allBtn.className = 'quick-btn';
    allBtn.textContent = 'ทั้งหมด';
    allBtn.onclick = () => {
        const maxVal = state.txMode === 'deposit' ? (state.data.cash || 0) : (state.data.bank || 0);
        el('amount-input').value = maxVal > 0 ? maxVal : '';
    };
    quickWrap.appendChild(allBtn);

    // Quick contacts
    const contactsWrap = el('quick-contacts-wrap');
    const contactsList = el('quick-contacts-list');
    contactsList.innerHTML = '';
    if (d.quickContacts && d.quickContacts.length > 0) {
        contactsWrap.classList.remove('hidden');
        d.quickContacts.forEach((c) => {
            const chip = document.createElement('button');
            chip.type = 'button';
            chip.className = 'contact-chip';
            chip.textContent = `${c.name} • ${c.phoneNumber}`;
            chip.onclick = () => {
                setTargetMode('phone');
                el('target-input').value = c.phoneNumber;
                triggerLookupTarget();
            };
            contactsList.appendChild(chip);
        });
    } else {
        contactsWrap.classList.add('hidden');
    }

    // Security tab state
    el('pin-status-text').textContent = d.hasPin ? 'เปิดใช้งานรหัส PIN 4 หลักแล้ว' : 'ยังไม่ได้ตั้งค่ารหัส PIN';
    const badge = el('pin-status-badge');
    badge.textContent = d.hasPin ? 'ปลอดภัย' : 'ยังไม่ตั้งค่า';
    badge.className = `status-badge ${d.hasPin ? 'active' : 'warn'}`;
    el('current-pin-wrap').classList.toggle('hidden', !d.hasPin);

    renderHistory();
}

function setTab(tab) {
    state.activeTab = tab;
    document.querySelectorAll('.nav-item').forEach((b) => b.classList.toggle('active', b.dataset.tab === tab));
    document.querySelectorAll('.tab-panel').forEach((p) => p.classList.toggle('active', p.id === `tab-${tab}`));
}

function setTxMode(mode) {
    state.txMode = mode;
    document.querySelectorAll('.action-card').forEach((c) => c.classList.toggle('active', c.dataset.mode === mode));

    const titles = {
        deposit: 'ทำรายการ : ฝากเงิน',
        withdraw: 'ทำรายการ : ถอนเงิน',
        transfer: 'ทำรายการ : โอนเงิน'
    };
    el('tx-mode-title').textContent = titles[mode] || 'ทำรายการ';

    const isTransfer = mode === 'transfer';
    el('transfer-fields').classList.toggle('hidden', !isTransfer);
    const fee = state.config.transfer?.FeePercent || 0;
    const feeBadge = el('transfer-fee-badge');
    feeBadge.textContent = fee > 0 ? `ค่าธรรมเนียม ${fee}%` : 'ค่าธรรมเนียม 0%';
    feeBadge.classList.toggle('hidden', !isTransfer);
}

function setTargetMode(mode) {
    state.targetMode = mode;
    document.querySelectorAll('.target-mode-btn').forEach((b) => b.classList.toggle('active', b.dataset.targetMode === mode));
    el('target-input').placeholder = mode === 'id' ? 'ระบุ ID ผู้เล่นปลายทาง เช่น 1' : 'ระบุเบอร์โทร 6 หลัก เช่น 422008';
    el('target-preview').classList.add('hidden');
    if (el('target-input').value.trim()) {
        triggerLookupTarget();
    }
}

function triggerLookupTarget() {
    clearTimeout(state.lookupTimer);
    const val = el('target-input').value.trim();
    const preview = el('target-preview');
    if (!val) {
        preview.classList.add('hidden');
        return;
    }
    state.lookupTimer = setTimeout(async () => {
        const res = await nuiPost('lookupTarget', { mode: state.targetMode, target: val });
        if (res && res.ok) {
            preview.className = 'target-preview ok';
            preview.textContent = `✓ ผู้รับ: ${res.name}${res.online ? ' (ออนไลน์)' : ' (ออฟไลน์)'}`;
            preview.classList.remove('hidden');
        } else {
            preview.className = 'target-preview err';
            preview.textContent = `✕ ${res?.error || 'ไม่พบปลายทาง'}`;
            preview.classList.remove('hidden');
        }
    }, 260);
}

function renderHistory() {
    const tbody = el('tx-tbody');
    const empty = el('tx-empty');
    tbody.innerHTML = '';

    const search = state.historySearch.toLowerCase();
    const list = (state.data.transactions || []).filter((tx) => {
        if (state.historyFilter === 'deposit' && tx.tx_type !== 'deposit') return false;
        if (state.historyFilter === 'withdraw' && tx.tx_type !== 'withdraw') return false;
        if (state.historyFilter === 'transfer' && tx.tx_type !== 'transfer_in' && tx.tx_type !== 'transfer_out') return false;
        if (search) {
            const hay = `${tx.detail || ''} ${tx.peer_name || ''} ${tx.peer_number || ''}`.toLowerCase();
            if (!hay.includes(search)) return false;
        }
        return true;
    });

    if (list.length === 0) {
        empty.classList.remove('hidden');
        return;
    }
    empty.classList.add('hidden');

    const typeLabels = {
        deposit: 'ฝากเงิน',
        withdraw: 'ถอนเงิน',
        transfer_out: 'โอนออก',
        transfer_in: 'รับโอน'
    };

    list.forEach((tx) => {
        const tr = document.createElement('tr');
        tr.innerHTML = `
            <td><span class="type-badge ${tx.tx_type}">${typeLabels[tx.tx_type] || tx.tx_type}</span></td>
            <td><strong>${formatMoney(tx.amount)}</strong></td>
            <td>${escapeHtml(tx.detail || '-')}</td>
            <td>${escapeHtml(tx.created_at_fmt || '-')}</td>
        `;
        tr.onclick = () => openSlipModal(tx, typeLabels[tx.tx_type] || tx.tx_type);
        tbody.appendChild(tr);
    });
}

function escapeHtml(str) {
    return String(str)
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;');
}

function openSlipModal(tx, label) {
    el('slip-title').textContent = `สลิป${label}`;
    el('slip-amount').textContent = formatMoney(tx.amount);
    const rows = [
        ['เลขที่อ้างอิง', `#TX-${String(tx.id).padStart(6, '0')}`],
        ['ประเภท', label],
        ['รายละเอียด', tx.detail || '-'],
        ['ยอดคงเหลือหลังทำรายการ', formatMoney(tx.balance_after || 0)],
        ['วัน-เวลา', tx.created_at_fmt || '-']
    ];
    el('slip-rows').innerHTML = rows
        .map(([k, v]) => `<div class="slip-row"><span>${escapeHtml(k)}</span><span>${escapeHtml(v)}</span></div>`)
        .join('');
    el('slip-modal').classList.remove('hidden');
}

// PIN Modal
function openPinModal(purpose, pendingAction = null) {
    state.pinModal.active = true;
    state.pinModal.purpose = purpose;
    state.pinModal.buffer = '';
    state.pinModal.pendingAction = pendingAction;

    if (purpose === 'setup') {
        el('pin-modal-title').textContent = 'ตั้งรหัส PIN 4 หลัก';
        el('pin-modal-sub').textContent = 'กรุณาตั้งรหัส PIN สำหรับใช้งานธนาคารครั้งแรก';
    } else if (purpose === 'transfer') {
        el('pin-modal-title').textContent = 'ยืนยันการโอนเงิน';
        el('pin-modal-sub').textContent = 'กรอกรหัส PIN 4 หลักเพื่อยืนยันการโอน';
    } else {
        el('pin-modal-title').textContent = 'กรุณากรอกรหัส PIN';
        el('pin-modal-sub').textContent = 'ใส่รหัส PIN 4 หลักเพื่อเข้าใช้งานระบบธนาคาร';
    }

    el('pin-error').classList.add('hidden');
    updatePinDots();
    el('pin-modal').classList.remove('hidden');
}

function closePinModal() {
    state.pinModal.active = false;
    state.pinModal.buffer = '';
    state.pinModal.pendingAction = null;
    el('pin-modal').classList.add('hidden');
}

function updatePinDots() {
    const dots = el('pin-dots').children;
    for (let i = 0; i < dots.length; i++) {
        dots[i].classList.toggle('filled', i < state.pinModal.buffer.length);
    }
}

function shakePin(errMsg) {
    const dotsWrap = el('pin-dots');
    dotsWrap.classList.remove('shake');
    void dotsWrap.offsetWidth;
    dotsWrap.classList.add('shake');
    if (errMsg) {
        el('pin-error').textContent = errMsg;
        el('pin-error').classList.remove('hidden');
    }
    state.pinModal.buffer = '';
    updatePinDots();
}

async function handlePinInput(key) {
    if (!state.pinModal.active) return;

    if (key === 'clear') {
        state.pinModal.buffer = '';
        updatePinDots();
        return;
    }
    if (key === 'back') {
        state.pinModal.buffer = state.pinModal.buffer.slice(0, -1);
        updatePinDots();
        return;
    }

    if (!/^\d$/.test(key) || state.pinModal.buffer.length >= 4) return;
    state.pinModal.buffer += key;
    updatePinDots();

    if (state.pinModal.buffer.length === 4) {
        const pin = state.pinModal.buffer;
        if (state.pinModal.purpose === 'setup') {
            const res = await nuiPost('setPin', { pin });
            if (res && res.ok) {
                state.data.hasPin = true;
                closePinModal();
                renderDashboard();
            } else {
                shakePin(res?.error || 'ตั้งรหัส PIN ไม่สำเร็จ');
            }
        } else if (state.pinModal.purpose === 'unlock') {
            const res = await nuiPost('verifyPin', { pin });
            if (res && res.ok) {
                closePinModal();
            } else {
                shakePin(res?.error || 'รหัส PIN ไม่ถูกต้อง');
            }
        } else if (state.pinModal.purpose === 'transfer') {
            const cb = state.pinModal.pendingAction;
            closePinModal();
            if (typeof cb === 'function') cb(pin);
        }
    }
}

async function executeTransaction(pinCode = null) {
    if (state.submitting) return;
    const amount = Math.floor(Number(el('amount-input').value) || 0);
    if (amount <= 0) {
        el('amount-input').focus();
        return;
    }

    if (state.txMode === 'transfer') {
        const target = el('target-input').value.trim();
        if (!target) {
            el('target-input').focus();
            return;
        }
        if (state.config.pin?.Enabled && state.config.pin?.RequireOnTransfer && !pinCode) {
            openPinModal('transfer', (verifiedPin) => executeTransaction(verifiedPin));
            return;
        }
    }

    state.submitting = true;
    const btn = el('btn-submit');
    btn.disabled = true;
    btn.querySelector('.btn-spinner').classList.remove('hidden');

    const prevBank = state.data.bank || 0;
    const prevCash = state.data.cash || 0;
    let res;

    if (state.txMode === 'deposit') {
        res = await nuiPost('deposit', { amount });
    } else if (state.txMode === 'withdraw') {
        res = await nuiPost('withdraw', { amount });
    } else {
        res = await nuiPost('transfer', {
            mode: state.targetMode,
            target: el('target-input').value.trim(),
            note: el('note-input').value.trim(),
            amount,
            pin: pinCode
        });
    }

    state.submitting = false;
    btn.disabled = false;
    btn.querySelector('.btn-spinner').classList.add('hidden');

    if (res && res.ok) {
        state.data = res;
        el('amount-input').value = '';
        if (state.txMode === 'transfer') {
            el('note-input').value = '';
        }
        renderDashboard(prevBank, prevCash);
    }
}

function closeUI() {
    state.isOpen = false;
    closePinModal();
    el('slip-modal').classList.add('hidden');
    el('app').classList.add('hidden');
    nuiPost('close');
}

// Event Listeners
document.querySelectorAll('.nav-item').forEach((btn) => {
    btn.addEventListener('click', () => setTab(btn.dataset.tab));
});

document.querySelectorAll('.action-card').forEach((card) => {
    card.addEventListener('click', () => setTxMode(card.dataset.mode));
});

document.querySelectorAll('.target-mode-btn').forEach((btn) => {
    btn.addEventListener('click', () => setTargetMode(btn.dataset.targetMode));
});

el('target-input').addEventListener('input', triggerLookupTarget);
el('btn-submit').addEventListener('click', () => executeTransaction(null));
el('btn-logout').addEventListener('click', closeUI);
el('slip-close-btn').addEventListener('click', () => el('slip-modal').classList.add('hidden'));

document.querySelectorAll('.filter-pill').forEach((pill) => {
    pill.addEventListener('click', () => {
        state.historyFilter = pill.dataset.filter;
        document.querySelectorAll('.filter-pill').forEach((p) => p.classList.toggle('active', p === pill));
        renderHistory();
    });
});

el('history-search').addEventListener('input', (e) => {
    state.historySearch = e.target.value.trim();
    renderHistory();
});

document.querySelectorAll('.num-key').forEach((k) => {
    k.addEventListener('click', () => handlePinInput(k.dataset.num));
});

el('pin-cancel-btn').addEventListener('click', () => {
    if (state.pinModal.purpose === 'transfer') {
        closePinModal();
    } else {
        closeUI();
    }
});

el('btn-save-pin').addEventListener('click', async () => {
    const currentPin = el('sec-current-pin').value.trim();
    const newPin = el('sec-new-pin').value.trim();
    const confirmPin = el('sec-confirm-pin').value.trim();

    if (!/^\d{4}$/.test(newPin) || newPin !== confirmPin) {
        return;
    }

    const res = await nuiPost('changePin', { currentPin, newPin });
    if (res && res.ok) {
        state.data.hasPin = true;
        el('sec-current-pin').value = '';
        el('sec-new-pin').value = '';
        el('sec-confirm-pin').value = '';
        renderDashboard();
    }
});

window.addEventListener('keydown', (e) => {
    if (!state.isOpen) return;

    if (e.key === 'Escape') {
        if (!el('slip-modal').classList.contains('hidden')) {
            el('slip-modal').classList.add('hidden');
            return;
        }
        if (state.pinModal.active && state.pinModal.purpose === 'transfer') {
            closePinModal();
            return;
        }
        closeUI();
        return;
    }

    if (state.pinModal.active) {
        if (/^\d$/.test(e.key)) handlePinInput(e.key);
        else if (e.key === 'Backspace') handlePinInput('back');
        return;
    }

    if (e.key === 'Enter' && state.activeTab === 'home') {
        executeTransaction(null);
    }
});

window.addEventListener('message', (event) => {
    const msg = event.data;
    if (!msg || !msg.action) return;

    if (msg.action === 'open') {
        state.isOpen = true;
        state.config = { ...state.config, ...(msg.config || {}) };
        state.data = msg.data || state.data;
        setTab('home');
        setTxMode('deposit');
        setTargetMode('id');
        el('amount-input').value = '';
        el('target-input').value = '';
        el('note-input').value = '';
        renderDashboard(state.data.bank, state.data.cash);
        el('app').classList.remove('hidden');

        if (state.config.pin?.Enabled && state.config.pin?.RequireOnOpen) {
            if (!state.data.hasPin) {
                openPinModal('setup');
            } else {
                openPinModal('unlock');
            }
        }
    } else if (msg.action === 'close') {
        state.isOpen = false;
        closePinModal();
        el('app').classList.add('hidden');
    }
});
