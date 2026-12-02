Config = {}

-- แบรนด์และข้อความใน UI
Config.BrandName = 'ALLIN BANKING'
Config.BrandSubtitle = 'โปรดระวังมิจฉาชีพ เช็คให้ดีก่อนทำการโอนเงินทุกครั้ง'
Config.Currency = '$'

-- ปุ่มเปิดธนาคาร (38 = E)
Config.OpenKey = 38
Config.KeyLabel = 'E'
Config.InteractDistanceBank = 2.2
Config.InteractDistanceATM = 1.6

-- ปุ่มลัดจำนวนเงินในหน้าทำรายการ
Config.QuickAmounts = { 5000, 10000, 50000 }

-- ระบบรหัส PIN 4 หลัก
Config.Pin = {
    Enabled = true,
    Length = 4,
    RequireOnOpen = true,      -- ถาม PIN ตอนเปิดหน้าธนาคาร (ผู้ใช้ใหม่จะให้ตั้ง PIN ครั้งแรก)
    RequireOnTransfer = true,  -- ถาม PIN ยืนยันก่อนโอนเงินทุกครั้ง
    MaxAttempts = 5,           -- ผิดได้สูงสุดกี่ครั้งก่อนล็อกชั่วคราว
    LockSeconds = 60           -- ระยะเวลาล็อก (วินาที)
}

-- ตั้งค่าธุรกรรม
Config.Transfer = {
    MinAmount = 1,
    MaxAmount = 50000000,
    FeePercent = 0             -- ค่าธรรมเนียมโอน (%) เช่น 0 = ฟรี
}

Config.Deposit = {
    MinAmount = 1,
    MaxAmount = 100000000
}

Config.Withdraw = {
    MinAmount = 1,
    MaxAmount = 100000000
}

-- Blip บนแผนที่สำหรับสาขาธนาคาร
Config.Blip = {
    Enabled = true,
    Sprite = 108,
    Color = 2,
    Scale = 0.72,
    Label = 'ธนาคาร (ALLIN Bank)'
}

-- ขอบเขตเมือง Los Santos (Y <= MaxY จะตรวจจับตู้ ATM ทั่วเมืองอัตโนมัติ)
-- นอกเมือง (Y > MaxY) จะเปิดให้ใช้เฉพาะสาขาธนาคารและตู้ ATM หน้ามินิมาร์ท/ปั๊มน้ำมันที่กำหนดด้านล่าง
Config.CityBounds = {
    MinY = -3600.0,
    MaxY = 1200.0
}

-- รุ่นของ Prop ตู้ ATM ที่ตรวจจับอัตโนมัติในเขตเมือง
Config.ATMModels = {
    `prop_atm_01`,
    `prop_atm_02`,
    `prop_atm_03`,
    `prop_fleeca_atm`
}

-- จุดสาขาธนาคาร (ทั้งในเมืองและนอกเมือง)
Config.Banks = {
    -- ในเมือง Los Santos
    { label = 'Fleeca Bank (Legion Square)', coords = vector3(149.91, -1040.74, 29.37) },
    { label = 'Fleeca Bank (Hawick Ave)',    coords = vector3(314.23, -279.05, 54.17) },
    { label = 'Fleeca Bank (Rockford Hills)',coords = vector3(-351.23, -49.89, 49.04) },
    { label = 'Fleeca Bank (Del Perro)',     coords = vector3(-1212.88, -330.72, 37.78) },
    { label = 'Fleeca Bank (Great Ocean)',   coords = vector3(-2962.60, 482.91, 15.70) },
    { label = 'Pacific Standard Bank',       coords = vector3(241.72, 225.19, 106.29) },
    { label = 'Maze Bank (Alta)',            coords = vector3(-1308.92, -824.11, 17.15) },
    -- นอกเมือง (สาขาหลัก)
    { label = 'Fleeca Bank (Route 68 / Harmony)', coords = vector3(1175.06, 2706.84, 38.09) },
    { label = 'Blaine County Savings (Paleto)',   coords = vector3(-112.22, 6469.98, 31.63) }
}

-- ตู้ ATM นอกเมือง (เฉพาะตรงร้านค้า / ปั๊มน้ำมันเท่านั้น)
Config.OutCityStoreATMs = {
    { label = 'ATM ร้านค้า (Sandy Shores 24/7)',     coords = vector3(1968.14, 3743.56, 32.34) },
    { label = 'ATM ปั๊มน้ำมัน (Sandy Shores LTD)',   coords = vector3(1703.02, 4933.54, 42.06) },
    { label = 'ATM ร้านค้า (Grapeseed LTD)',         coords = vector3(1686.78, 4815.92, 42.01) },
    { label = 'ATM ปั๊มน้ำมัน (Route 68)',           coords = vector3(1171.60, 2702.50, 38.17) },
    { label = 'ATM ร้านค้า (Harmony 24/7)',          coords = vector3(540.32, 2671.05, 42.16) },
    { label = 'ATM ร้านค้า (Chumash Plaza)',         coords = vector3(-3241.10, 997.45, 12.55) },
    { label = 'ATM ร้านค้า (Paleto Bay 24/7)',       coords = vector3(1735.16, 6410.42, 35.04) },
    { label = 'ATM ร้านค้า (Paleto Bay Liquor)',     coords = vector3(-165.10, 6320.92, 31.58) },
    { label = 'ATM ปั๊มน้ำมัน (Mount Chiliad)',      coords = vector3(2558.78, 351.02, 108.62) },
    { label = 'ATM ร้านค้า (Tataviam Truckstop)',    coords = vector3(2564.32, 2585.10, 38.08) }
}
