ESX = exports['es_extended']:getSharedObject()

local isUIOpen = false
local showingTextUI = false
local currentPromptLabel = nil

local function notify(msg, nType, title)
    exports['allin_notify']:Send({
        type = nType or 'info',
        title = title or Config.BrandName,
        message = msg,
        duration = 4500
    })
end

local function isInCity(coords)
    return coords.y >= Config.CityBounds.MinY and coords.y <= Config.CityBounds.MaxY
end

local function findNearbyAccessPoint(pedCoords)
    -- 1. ตรวจจับสาขาธนาคาร (ทั้งในเมืองและนอกเมือง)
    for _, bank in ipairs(Config.Banks) do
        local dist = #(pedCoords - bank.coords)
        if dist <= Config.InteractDistanceBank then
            return bank.coords, Config.InteractDistanceBank, 'เปิดธนาคาร • ' .. bank.label
        end
    end

    -- 2. ตรวจจับตู้ ATM นอกเมือง (เฉพาะตรงร้านค้า/ปั๊มน้ำมัน)
    for _, atm in ipairs(Config.OutCityStoreATMs) do
        local dist = #(pedCoords - atm.coords)
        if dist <= Config.InteractDistanceATM then
            return atm.coords, Config.InteractDistanceATM, 'ใช้งานตู้ ATM • ' .. atm.label
        end
    end

    -- 3. ตรวจจับ Prop ตู้ ATM ทั่วเมืองอัตโนมัติ (เฉพาะในเขตเมือง Los Santos)
    if isInCity(pedCoords) then
        for _, modelHash in ipairs(Config.ATMModels) do
            local obj = GetClosestObjectOfType(pedCoords.x, pedCoords.y, pedCoords.z, Config.InteractDistanceATM, modelHash, false, false, false)
            if obj ~= 0 and DoesEntityExist(obj) then
                return GetEntityCoords(obj), Config.InteractDistanceATM + 0.35, 'ใช้งานตู้ ATM • ' .. Config.BrandName
            end
        end
    end

    return nil, 0, nil
end

local function openBankingUI()
    if isUIOpen then return end

    ESX.TriggerServerCallback('allin_banking:getDashboard', function(res)
        if not res or not res.ok then
            notify(res and res.error or 'ไม่สามารถเปิดระบบธนาคารได้', 'error')
            return
        end

        isUIOpen = true
        if showingTextUI then
            exports['allin_textui']:Hide('allin_banking')
            showingTextUI = false
            currentPromptLabel = nil
        end

        SetNuiFocus(true, true)
        SendNUIMessage({
            action = 'open',
            config = {
                brandName = Config.BrandName,
                brandSubtitle = Config.BrandSubtitle,
                currency = Config.Currency,
                quickAmounts = Config.QuickAmounts,
                pin = Config.Pin,
                transfer = Config.Transfer
            },
            data = res
        })
    end)
end

local function closeBankingUI()
    if not isUIOpen then return end
    isUIOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

-- สร้าง Blip สาขาธนาคาร
CreateThread(function()
    if not Config.Blip.Enabled then return end
    for _, bank in ipairs(Config.Banks) do
        local blip = AddBlipForCoord(bank.coords.x, bank.coords.y, bank.coords.z)
        SetBlipSprite(blip, Config.Blip.Sprite)
        SetBlipDisplay(blip, 4)
        SetBlipScale(blip, Config.Blip.Scale)
        SetBlipColour(blip, Config.Blip.Color)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(Config.Blip.Label)
        EndTextCommandSetBlipName(blip)
    end
end)

-- ลูปตรวจจับจุดเปิดธนาคาร (0.00ms เมื่ออยู่นอกระยะ, <= 0.01ms เมื่ออยู่หน้าตู้)
CreateThread(function()
    local cachedPoint = nil
    local cachedRadius = 0.0
    local cachedLabel = nil

    while true do
        local sleep = 650
        if not isUIOpen then
            local ped = PlayerPedId()
            if not IsPedInAnyVehicle(ped, false) then
                local coords = GetEntityCoords(ped)

                if cachedPoint then
                    if #(coords - cachedPoint) <= cachedRadius then
                        sleep = 0
                        if not showingTextUI or currentPromptLabel ~= cachedLabel then
                            exports['allin_textui']:Show(cachedLabel, Config.KeyLabel, 'allin_banking')
                            showingTextUI = true
                            currentPromptLabel = cachedLabel
                        end
                        if IsControlJustReleased(0, Config.OpenKey) then
                            openBankingUI()
                        end
                    else
                        cachedPoint = nil
                        cachedRadius = 0.0
                        cachedLabel = nil
                        if showingTextUI then
                            exports['allin_textui']:Hide('allin_banking')
                            showingTextUI = false
                            currentPromptLabel = nil
                        end
                    end
                else
                    local pt, rad, label = findNearbyAccessPoint(coords)
                    if pt then
                        cachedPoint = pt
                        cachedRadius = rad
                        cachedLabel = label
                        sleep = 0
                        if not showingTextUI or currentPromptLabel ~= cachedLabel then
                            exports['allin_textui']:Show(cachedLabel, Config.KeyLabel, 'allin_banking')
                            showingTextUI = true
                            currentPromptLabel = cachedLabel
                        end
                    elseif showingTextUI then
                        exports['allin_textui']:Hide('allin_banking')
                        showingTextUI = false
                        currentPromptLabel = nil
                    end
                end
            else
                cachedPoint = nil
                if showingTextUI then
                    exports['allin_textui']:Hide('allin_banking')
                    showingTextUI = false
                    currentPromptLabel = nil
                end
            end
        else
            cachedPoint = nil
        end
        Wait(sleep)
    end
end)

-- NUI Callbacks
RegisterNUICallback('close', function(_, cb)
    closeBankingUI()
    cb('ok')
end)

RegisterNUICallback('refresh', function(_, cb)
    ESX.TriggerServerCallback('allin_banking:getDashboard', function(res)
        cb(res or { ok = false })
    end)
end)

RegisterNUICallback('setPin', function(data, cb)
    ESX.TriggerServerCallback('allin_banking:setPin', function(res)
        if res and res.ok then
            notify('ตั้งรหัส PIN เรียบร้อยแล้ว', 'success')
        elseif res and res.error then
            notify(res.error, 'error')
        end
        cb(res or { ok = false })
    end, data)
end)

RegisterNUICallback('verifyPin', function(data, cb)
    ESX.TriggerServerCallback('allin_banking:verifyPin', function(res)
        if res and not res.ok and res.error then
            notify(res.error, 'error')
        end
        cb(res or { ok = false })
    end, data)
end)

RegisterNUICallback('changePin', function(data, cb)
    ESX.TriggerServerCallback('allin_banking:changePin', function(res)
        if res and res.ok then
            notify('เปลี่ยนรหัส PIN สำเร็จ', 'success')
        elseif res and res.error then
            notify(res.error, 'error')
        end
        cb(res or { ok = false })
    end, data)
end)

RegisterNUICallback('deposit', function(data, cb)
    ESX.TriggerServerCallback('allin_banking:deposit', function(res)
        if res and res.ok then
            notify(res.message or 'ฝากเงินสำเร็จ', 'success')
        elseif res and res.error then
            notify(res.error, 'error')
        end
        cb(res or { ok = false })
    end, data)
end)

RegisterNUICallback('withdraw', function(data, cb)
    ESX.TriggerServerCallback('allin_banking:withdraw', function(res)
        if res and res.ok then
            notify(res.message or 'ถอนเงินสำเร็จ', 'success')
        elseif res and res.error then
            notify(res.error, 'error')
        end
        cb(res or { ok = false })
    end, data)
end)

RegisterNUICallback('lookupTarget', function(data, cb)
    ESX.TriggerServerCallback('allin_banking:lookupTarget', function(res)
        cb(res or { ok = false })
    end, data)
end)

RegisterNUICallback('transfer', function(data, cb)
    ESX.TriggerServerCallback('allin_banking:transfer', function(res)
        if res and res.ok then
            notify(res.message or 'โอนเงินสำเร็จ', 'success')
        elseif res and res.error then
            notify(res.error, 'error')
        end
        cb(res or { ok = false })
    end, data)
end)

AddEventHandler('onResourceStop', function(resName)
    if resName == GetCurrentResourceName() then
        if showingTextUI then
            exports['allin_textui']:Hide('allin_banking')
        end
        if isUIOpen then
            SetNuiFocus(false, false)
        end
    end
end)
