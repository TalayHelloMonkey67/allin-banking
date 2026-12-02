ESX = exports['es_extended']:getSharedObject()

local function hashPin(identifier, pin)
    local str = tostring(identifier) .. ':ALLIN_BANK_SALT_2026:' .. tostring(pin)
    local h1, h2 = 5381, 2166136261
    for i = 1, #str do
        local b = string.byte(str, i)
        h1 = ((h1 * 33) + b) % 4294967296
        h2 = ((h2 ~ b) * 16777619) % 4294967296
    end
    return string.format('%08x%08x', h1, h2)
end

local function isValidPinFormat(pin)
    local s = tostring(pin or '')
    local len = Config.Pin.Length or 4
    return #s == len and s:match('^%d+$') ~= nil
end

MySQL.ready(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `allin_bank_accounts` (
            `identifier` VARCHAR(60) NOT NULL,
            `pin_code` VARCHAR(16) DEFAULT NULL,
            `failed_attempts` INT DEFAULT 0,
            `locked_until` BIGINT DEFAULT 0,
            `updated_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`identifier`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])

    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `allin_bank_tx` (
            `id` INT AUTO_INCREMENT PRIMARY KEY,
            `identifier` VARCHAR(60) NOT NULL,
            `tx_type` VARCHAR(24) NOT NULL,
            `amount` BIGINT NOT NULL,
            `detail` VARCHAR(160) NOT NULL,
            `peer_name` VARCHAR(64) DEFAULT NULL,
            `peer_number` VARCHAR(16) DEFAULT NULL,
            `peer_id` INT DEFAULT NULL,
            `balance_after` BIGINT DEFAULT 0,
            `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            INDEX `idx_ident_created` (`identifier`, `id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])
end)

local function ensureBankAccount(identifier)
    local row = MySQL.single.await('SELECT * FROM allin_bank_accounts WHERE identifier = ?', { identifier })
    if not row then
        MySQL.insert.await('INSERT IGNORE INTO allin_bank_accounts (identifier) VALUES (?)', { identifier })
        row = MySQL.single.await('SELECT * FROM allin_bank_accounts WHERE identifier = ?', { identifier })
    end
    return row
end

local function getPhoneNumberByIdentifier(identifier)
    return MySQL.scalar.await('SELECT phone_number FROM allin_phone_users WHERE identifier = ?', { identifier })
end

local function syncPhoneBank(xPlayer)
    if not xPlayer then return end
    local bankAcc = xPlayer.getAccount('bank')
    local cashAcc = xPlayer.getAccount('money')
    local tx = MySQL.query.await('SELECT * FROM allin_phone_bank_tx WHERE identifier = ? ORDER BY id DESC LIMIT 40', { xPlayer.identifier }) or {}
    TriggerClientEvent('allin_phone:syncBank', xPlayer.source, {
        bank = bankAcc and bankAcc.money or 0,
        cash = cashAcc and cashAcc.money or 0,
        transactions = tx
    })
end

local function getRecentTransactions(identifier)
    return MySQL.query.await([[
        SELECT id, tx_type, amount, detail, peer_name, peer_number, peer_id, balance_after,
               DATE_FORMAT(created_at, '%d/%m/%Y %H:%i') AS created_at_fmt
        FROM allin_bank_tx
        WHERE identifier = ?
        ORDER BY id DESC
        LIMIT 60
    ]], { identifier }) or {}
end

local function getQuickContacts(identifier)
    local contacts = MySQL.query.await([[
        SELECT contact_name AS name, contact_number AS phone_number
        FROM allin_phone_contacts
        WHERE owner_identifier = ?
        ORDER BY id DESC
        LIMIT 12
    ]], { identifier }) or {}

    local recentPeers = MySQL.query.await([[
        SELECT peer_name AS name, peer_number AS phone_number, MAX(id) AS last_id
        FROM allin_bank_tx
        WHERE identifier = ? AND peer_number IS NOT NULL AND peer_number != ''
        GROUP BY peer_number, peer_name
        ORDER BY last_id DESC
        LIMIT 8
    ]], { identifier }) or {}

    local seen = {}
    local merged = {}
    for _, c in ipairs(contacts) do
        if c.phone_number and not seen[c.phone_number] then
            seen[c.phone_number] = true
            merged[#merged + 1] = { name = c.name, phoneNumber = c.phone_number, source = 'contact' }
        end
    end
    for _, p in ipairs(recentPeers) do
        if p.phone_number and not seen[p.phone_number] then
            seen[p.phone_number] = true
            merged[#merged + 1] = { name = p.name or ('เบอร์ ' .. p.phone_number), phoneNumber = p.phone_number, source = 'recent' }
        end
    end
    return merged
end

local function buildDashboardPayload(xPlayer)
    local ident = xPlayer.identifier
    local acc = ensureBankAccount(ident)
    local bankAcc = xPlayer.getAccount('bank')
    local cashAcc = xPlayer.getAccount('money')
    local phoneNumber = getPhoneNumberByIdentifier(ident)
    local avatarUrl = MySQL.scalar.await('SELECT avatar_url FROM allin_phone_social_profiles WHERE identifier = ?', { ident })
    local now = os.time()
    local lockedRemaining = 0
    if acc and (acc.locked_until or 0) > now then
        lockedRemaining = acc.locked_until - now
    end

    return {
        ok = true,
        name = xPlayer.getName(),
        serverId = xPlayer.source,
        phoneNumber = phoneNumber or '',
        avatarUrl = avatarUrl,
        bank = bankAcc and bankAcc.money or 0,
        cash = cashAcc and cashAcc.money or 0,
        hasPin = acc and acc.pin_code ~= nil and acc.pin_code ~= '',
        lockedRemaining = lockedRemaining,
        transactions = getRecentTransactions(ident),
        quickContacts = getQuickContacts(ident)
    }
end

local function verifyPlayerPin(xPlayer, pin)
    if not Config.Pin.Enabled then
        return true, nil
    end
    local acc = ensureBankAccount(xPlayer.identifier)
    if not acc or not acc.pin_code or acc.pin_code == '' then
        return false, 'กรุณาตั้งรหัส PIN ก่อนทำรายการ'
    end

    local now = os.time()
    if (acc.locked_until or 0) > now then
        return false, ('บัญชีถูกล็อกชั่วคราว กรุณารอ %d วินาที'):format(acc.locked_until - now)
    end

    if not isValidPinFormat(pin) then
        return false, ('รหัส PIN ต้องเป็นตัวเลข %d หลัก'):format(Config.Pin.Length or 4)
    end

    if acc.pin_code ~= hashPin(xPlayer.identifier, pin) then
        local attempts = (acc.failed_attempts or 0) + 1
        local maxAttempts = Config.Pin.MaxAttempts or 5
        if attempts >= maxAttempts then
            local lockUntil = now + (Config.Pin.LockSeconds or 60)
            MySQL.update.await('UPDATE allin_bank_accounts SET failed_attempts = 0, locked_until = ? WHERE identifier = ?', { lockUntil, xPlayer.identifier })
            return false, ('กรอก PIN ผิดครบ %d ครั้ง ล็อกชั่วคราว %d วินาที'):format(maxAttempts, Config.Pin.LockSeconds or 60)
        else
            MySQL.update.await('UPDATE allin_bank_accounts SET failed_attempts = ? WHERE identifier = ?', { attempts, xPlayer.identifier })
            return false, ('รหัส PIN ไม่ถูกต้อง (เหลือโอกาส %d ครั้ง)'):format(maxAttempts - attempts)
        end
    end

    if (acc.failed_attempts or 0) > 0 or (acc.locked_until or 0) > 0 then
        MySQL.update.await('UPDATE allin_bank_accounts SET failed_attempts = 0, locked_until = 0 WHERE identifier = ?', { xPlayer.identifier })
    end
    return true, nil
end

ESX.RegisterServerCallback('allin_banking:getDashboard', function(source, cb)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer then cb({ ok = false, error = 'ไม่พบข้อมูลผู้เล่น' }) return end
    cb(buildDashboardPayload(xPlayer))
end)

ESX.RegisterServerCallback('allin_banking:setPin', function(source, cb, data)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer or not data then cb({ ok = false, error = 'ข้อมูลไม่ครบถ้วน' }) return end

    local acc = ensureBankAccount(xPlayer.identifier)
    if acc and acc.pin_code and acc.pin_code ~= '' then
        cb({ ok = false, error = 'บัญชีนี้มีรหัส PIN อยู่แล้ว' })
        return
    end

    if not isValidPinFormat(data.pin) then
        cb({ ok = false, error = ('รหัส PIN ต้องเป็นตัวเลข %d หลัก'):format(Config.Pin.Length or 4) })
        return
    end

    MySQL.update.await('UPDATE allin_bank_accounts SET pin_code = ?, failed_attempts = 0, locked_until = 0 WHERE identifier = ?', {
        hashPin(xPlayer.identifier, data.pin),
        xPlayer.identifier
    })
    cb({ ok = true })
end)

ESX.RegisterServerCallback('allin_banking:verifyPin', function(source, cb, data)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer or not data then cb({ ok = false, error = 'ข้อมูลไม่ครบถ้วน' }) return end

    local ok, err = verifyPlayerPin(xPlayer, data.pin)
    cb({ ok = ok, error = err })
end)

ESX.RegisterServerCallback('allin_banking:changePin', function(source, cb, data)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer or not data then cb({ ok = false, error = 'ข้อมูลไม่ครบถ้วน' }) return end

    local acc = ensureBankAccount(xPlayer.identifier)
    if acc and acc.pin_code and acc.pin_code ~= '' then
        local ok, err = verifyPlayerPin(xPlayer, data.currentPin)
        if not ok then
            cb({ ok = false, error = err })
            return
        end
    end

    if not isValidPinFormat(data.newPin) then
        cb({ ok = false, error = ('รหัส PIN ใหม่ต้องเป็นตัวเลข %d หลัก'):format(Config.Pin.Length or 4) })
        return
    end

    MySQL.update.await('UPDATE allin_bank_accounts SET pin_code = ?, failed_attempts = 0, locked_until = 0 WHERE identifier = ?', {
        hashPin(xPlayer.identifier, data.newPin),
        xPlayer.identifier
    })
    cb({ ok = true })
end)

ESX.RegisterServerCallback('allin_banking:deposit', function(source, cb, data)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer or not data then cb({ ok = false, error = 'ข้อมูลไม่ครบถ้วน' }) return end

    local amount = math.floor(tonumber(data.amount) or 0)
    if amount < (Config.Deposit.MinAmount or 1) or amount > (Config.Deposit.MaxAmount or 100000000) then
        cb({ ok = false, error = 'จำนวนเงินฝากไม่ถูกต้อง' })
        return
    end

    local cashAcc = xPlayer.getAccount('money')
    if not cashAcc or cashAcc.money < amount then
        cb({ ok = false, error = 'เงินสดติดตัวไม่เพียงพอ' })
        return
    end

    xPlayer.removeAccountMoney('money', amount)
    xPlayer.addAccountMoney('bank', amount)
    local newBank = xPlayer.getAccount('bank').money

    MySQL.insert.await(
        'INSERT INTO allin_bank_tx (identifier, tx_type, amount, detail, balance_after) VALUES (?, ?, ?, ?, ?)',
        { xPlayer.identifier, 'deposit', amount, 'ฝากเงินสดเข้าบัญชี', newBank }
    )
    MySQL.insert.await(
        'INSERT INTO allin_phone_bank_tx (identifier, tx_type, amount, title, peer_number) VALUES (?, ?, ?, ?, ?)',
        { xPlayer.identifier, 'in', amount, 'ฝากเงินสดเข้าบัญชี', nil }
    )

    syncPhoneBank(xPlayer)
    local payload = buildDashboardPayload(xPlayer)
    payload.message = ('ฝากเงิน $%s สำเร็จ'):format(amount)
    cb(payload)
end)

ESX.RegisterServerCallback('allin_banking:withdraw', function(source, cb, data)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer or not data then cb({ ok = false, error = 'ข้อมูลไม่ครบถ้วน' }) return end

    local amount = math.floor(tonumber(data.amount) or 0)
    if amount < (Config.Withdraw.MinAmount or 1) or amount > (Config.Withdraw.MaxAmount or 100000000) then
        cb({ ok = false, error = 'จำนวนเงินถอนไม่ถูกต้อง' })
        return
    end

    local bankAcc = xPlayer.getAccount('bank')
    if not bankAcc or bankAcc.money < amount then
        cb({ ok = false, error = 'ยอดเงินในบัญชีไม่เพียงพอ' })
        return
    end

    xPlayer.removeAccountMoney('bank', amount)
    xPlayer.addAccountMoney('money', amount)
    local newBank = xPlayer.getAccount('bank').money

    MySQL.insert.await(
        'INSERT INTO allin_bank_tx (identifier, tx_type, amount, detail, balance_after) VALUES (?, ?, ?, ?, ?)',
        { xPlayer.identifier, 'withdraw', amount, 'ถอนเงินสดจากบัญชี', newBank }
    )
    MySQL.insert.await(
        'INSERT INTO allin_phone_bank_tx (identifier, tx_type, amount, title, peer_number) VALUES (?, ?, ?, ?, ?)',
        { xPlayer.identifier, 'out', amount, 'ถอนเงินสดจากตู้', nil }
    )

    syncPhoneBank(xPlayer)
    local payload = buildDashboardPayload(xPlayer)
    payload.message = ('ถอนเงิน $%s สำเร็จ'):format(amount)
    cb(payload)
end)

local function resolveTargetPlayer(source, mode, rawTarget)
    local targetStr = tostring(rawTarget or ''):gsub('%s+', '')
    if targetStr == '' then
        return nil, 'กรุณาระบุปลายทาง'
    end

    if mode == 'id' then
        local targetId = tonumber(targetStr)
        if not targetId or targetId <= 0 then
            return nil, 'รหัส ID ผู้รับไม่ถูกต้อง'
        end
        if targetId == source then
            return nil, 'ไม่สามารถโอนเงินเข้าบัญชีตัวเองได้'
        end
        local tPlayer = ESX.GetPlayerFromId(targetId)
        if not tPlayer then
            return nil, ('ไม่พบผู้เล่น ID %d ออนไลน์อยู่ในขณะนี้'):format(targetId)
        end
        local tPhone = getPhoneNumberByIdentifier(tPlayer.identifier)
        return {
            identifier = tPlayer.identifier,
            name = tPlayer.getName(),
            serverId = tPlayer.source,
            phoneNumber = tPhone or '',
            online = true,
            xPlayer = tPlayer
        }, nil
    end

    -- mode == 'phone'
    local phoneRow = MySQL.single.await('SELECT identifier, phone_number FROM allin_phone_users WHERE phone_number = ?', { targetStr })
    if not phoneRow then
        return nil, 'ไม่พบหมายเลขโทรศัพท์ปลายทางในระบบ'
    end

    local selfPhone = getPhoneNumberByIdentifier(ESX.GetPlayerFromId(source).identifier)
    if selfPhone and selfPhone == phoneRow.phone_number then
        return nil, 'ไม่สามารถโอนเงินเข้าเบอร์ตัวเองได้'
    end

    local tPlayer = ESX.GetPlayerFromIdentifier(phoneRow.identifier)
    if tPlayer then
        return {
            identifier = tPlayer.identifier,
            name = tPlayer.getName(),
            serverId = tPlayer.source,
            phoneNumber = phoneRow.phone_number,
            online = true,
            xPlayer = tPlayer
        }, nil
    end

    local userRow = MySQL.single.await('SELECT firstname, lastname FROM users WHERE identifier = ?', { phoneRow.identifier })
    local fullName = userRow and ((userRow.firstname or '') .. ' ' .. (userRow.lastname or '')):gsub('^%s*(.-)%s*$', '%1') or ''
    if fullName == '' then
        fullName = 'บัญชีปลายทาง #' .. phoneRow.phone_number
    end

    return {
        identifier = phoneRow.identifier,
        name = fullName,
        serverId = nil,
        phoneNumber = phoneRow.phone_number,
        online = false,
        xPlayer = nil
    }, nil
end

ESX.RegisterServerCallback('allin_banking:lookupTarget', function(source, cb, data)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer or not data then cb({ ok = false, error = 'ข้อมูลไม่ครบถ้วน' }) return end

    local mode = data.mode == 'id' and 'id' or 'phone'
    local target, err = resolveTargetPlayer(source, mode, data.target)
    if not target then
        cb({ ok = false, error = err })
        return
    end

    cb({
        ok = true,
        name = target.name,
        serverId = target.serverId,
        phoneNumber = target.phoneNumber,
        online = target.online
    })
end)

ESX.RegisterServerCallback('allin_banking:transfer', function(source, cb, data)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer or not data then cb({ ok = false, error = 'ข้อมูลไม่ครบถ้วน' }) return end

    if Config.Pin.Enabled and Config.Pin.RequireOnTransfer then
        local pinOk, pinErr = verifyPlayerPin(xPlayer, data.pin)
        if not pinOk then
            cb({ ok = false, error = pinErr })
            return
        end
    end

    local amount = math.floor(tonumber(data.amount) or 0)
    if amount < (Config.Transfer.MinAmount or 1) or amount > (Config.Transfer.MaxAmount or 50000000) then
        cb({ ok = false, error = 'จำนวนเงินโอนไม่ถูกต้อง' })
        return
    end

    local mode = data.mode == 'id' and 'id' or 'phone'
    local target, err = resolveTargetPlayer(source, mode, data.target)
    if not target then
        cb({ ok = false, error = err })
        return
    end

    local feePercent = Config.Transfer.FeePercent or 0
    local fee = math.floor(amount * (feePercent / 100))
    local totalDebit = amount + fee

    local bankAcc = xPlayer.getAccount('bank')
    if not bankAcc or bankAcc.money < totalDebit then
        cb({ ok = false, error = 'ยอดเงินในบัญชีไม่เพียงพอ' })
        return
    end

    local senderPhone = getPhoneNumberByIdentifier(xPlayer.identifier) or ''
    local senderName = xPlayer.getName()
    local note = tostring(data.note or ''):sub(1, 60)

    xPlayer.removeAccountMoney('bank', totalDebit)
    local senderNewBank = xPlayer.getAccount('bank').money

    local targetDisplay = target.name
    if target.phoneNumber and target.phoneNumber ~= '' then
        targetDisplay = target.name .. ' (' .. target.phoneNumber .. ')'
    elseif target.serverId then
        targetDisplay = target.name .. ' (ID ' .. target.serverId .. ')'
    end

    local outDetail = 'โอนเงินไปยัง ' .. targetDisplay
    if note ~= '' then
        outDetail = outDetail .. ' - ' .. note
    end

    MySQL.insert.await(
        'INSERT INTO allin_bank_tx (identifier, tx_type, amount, detail, peer_name, peer_number, peer_id, balance_after) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        { xPlayer.identifier, 'transfer_out', amount, outDetail, target.name, target.phoneNumber ~= '' and target.phoneNumber or nil, target.serverId, senderNewBank }
    )
    MySQL.insert.await(
        'INSERT INTO allin_phone_bank_tx (identifier, tx_type, amount, title, peer_number) VALUES (?, ?, ?, ?, ?)',
        { xPlayer.identifier, 'out', amount, 'โอนเงินไปยัง ' .. (target.phoneNumber ~= '' and target.phoneNumber or target.name), target.phoneNumber ~= '' and target.phoneNumber or nil }
    )

    local targetNewBank = 0
    if target.xPlayer then
        target.xPlayer.addAccountMoney('bank', amount)
        targetNewBank = target.xPlayer.getAccount('bank').money
    else
        local accountsJson = MySQL.scalar.await('SELECT accounts FROM users WHERE identifier = ?', { target.identifier })
        if accountsJson then
            local accounts = json.decode(accountsJson) or {}
            accounts.bank = (accounts.bank or 0) + amount
            targetNewBank = accounts.bank
            MySQL.update.await('UPDATE users SET accounts = ? WHERE identifier = ?', { json.encode(accounts), target.identifier })
        end
    end

    local inDetail = 'รับโอนเงินจาก ' .. senderName .. (senderPhone ~= '' and (' (' .. senderPhone .. ')') or (' (ID ' .. source .. ')'))
    if note ~= '' then
        inDetail = inDetail .. ' - ' .. note
    end

    MySQL.insert.await(
        'INSERT INTO allin_bank_tx (identifier, tx_type, amount, detail, peer_name, peer_number, peer_id, balance_after) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        { target.identifier, 'transfer_in', amount, inDetail, senderName, senderPhone ~= '' and senderPhone or nil, source, targetNewBank }
    )
    MySQL.insert.await(
        'INSERT INTO allin_phone_bank_tx (identifier, tx_type, amount, title, peer_number) VALUES (?, ?, ?, ?, ?)',
        { target.identifier, 'in', amount, 'รับโอนเงินจาก ' .. (senderPhone ~= '' and senderPhone or senderName), senderPhone ~= '' and senderPhone or nil }
    )

    if target.xPlayer then
        syncPhoneBank(target.xPlayer)
        TriggerClientEvent('allin_phone:pushNotification', target.xPlayer.source, {
            app = 'banking',
            title = 'เงินเข้าบัญชี +$' .. amount,
            body = 'โอนจาก ' .. senderName .. (senderPhone ~= '' and (' (' .. senderPhone .. ')') or '')
        })
        TriggerClientEvent('allin_notify:send', target.xPlayer.source, {
            type = 'success',
            icon = 'bank',
            title = 'ได้รับเงินโอนเข้าบัญชี',
            message = ('+$%s จาก %s'):format(amount, senderName),
            duration = 5500
        })
    end

    syncPhoneBank(xPlayer)
    local payload = buildDashboardPayload(xPlayer)
    payload.message = ('โอนเงิน $%s ไปยัง %s สำเร็จ'):format(amount, target.name)
    cb(payload)
end)
