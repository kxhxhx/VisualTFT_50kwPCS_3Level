function writeRecivedRecord(identifier, ide, dlc, rtr, data)
    -- 1. 获取当前时间（小时、分钟、秒）
    local _, _, _, hour, min, sec = get_date_time()  -- 只取 hour, min, sec
    
    -- 2. 格式化时间为 "HH:MM:SS" 字符串
    local time_str = string.format("%02d:%02d:%02d", hour, min, sec)
    
    -- 3. 转换 data 数组为十六进制字符串
    local data_str = ""
    for i = 0, dlc - 1 do
        if data[i] ~= nil then
            data_str = data_str .. string.format("%02X", data[i])
        else
            data_str = data_str .. "00"  -- 默认补00
        end
    end

    -- 4. 拼接记录字符串
    -- 格式: "$NUM;时间;帧ID;扩展帧;远程帧;数据长度;数据"
    record_str = string.format("$NUM;%s;%s;%d;%X;%d;%d;%s",
        time_str,     -- 时间（HH:MM:SS）
        "接收",
        ide,  -- 扩展帧（0/1）
 		identifier,   -- 报文ID（十六进制）	
        rtr,  -- 远程帧（0/1）
        dlc,          -- 数据长度
        data_str      -- 数据（十六进制）
    )
    
    -- 5. 写入记录
    record_add(0, 9, record_str)
end
function writeSendRecord(identifier, ide, dlc, rtr, data)
    -- 1. 获取当前时间（小时、分钟、秒）
    local _, _, _, hour, min, sec = get_date_time()  -- 只取 hour, min, sec
    
    -- 2. 格式化时间为 "HH:MM:SS" 字符串
    local time_str = string.format("%02d:%02d:%02d", hour, min, sec)
    
    -- 3. 转换 data 数组为十六进制字符串
    local data_str = ""
    for i = 0, dlc - 1 do
        if data[i] ~= nil then
            data_str = data_str .. string.format("%02X", data[i])
        else
            data_str = data_str .. "00"  -- 默认补00
        end
    end

    -- 4. 拼接记录字符串
    -- 格式: "$NUM;时间;帧ID;扩展帧;远程帧;数据长度;数据"
    record_str = string.format("$NUM;%s;%s;%d;%X;%d;%d;%s",
        time_str,     -- 时间（HH:MM:SS）
        "发送",
        ide,  -- 扩展帧（0/1）
 		identifier,   -- 报文ID（十六进制）	
        rtr,  -- 远程帧（0/1）
        dlc,          -- 数据长度
        data_str      -- 数据（十六进制）
    )
    
    -- 5. 写入记录
    record_add(0, 9, record_str)
end

function pDataToHexString(pData)
    local hexParts = {}
    for i, byte in ipairs(pData) do
        -- 将每个字节转为2位十六进制，并补前导0（如 0x0A → "0A"）
        hexParts[i] = string.format("%02X", byte)
    end
    return table.concat(hexParts, " ")  -- 用空格连接
end

function HexStringToPData(hexStr)
    local pData = {}
    -- 移除所有空格和"0x"前缀（兼容处理）
    hexStr = hexStr:gsub("%s", ""):gsub("0x", ""):upper()
    
    -- 每2个字符解析为一个字节
    for i = 1, #hexStr / 2 do
        local byteStr = hexStr:sub((i-1)*2 + 1, i*2)
        pData[i] = tonumber(byteStr, 16)  -- 转换为十进制数值
    end
    
    return pData
end


function getTextData2Hex(text, dlc)
	local hex_str = text
	local data = {}
	hex_str = hex_str:gsub("%s", ""):gsub("0x", ""):upper()	
	for i = 0, dlc - 1 do
		-- 截取每2个字符（如 "FF", "12"...）
		local byte_str = hex_str:sub(i * 2 + 1, i * 2 + 2)
		-- 转换为16进制数值（如 "FF" → 255）
		data[i] = tonumber(byte_str, 16)
	end
	return data
end

function bytesToStr(data, num, dlc)
    -- 计算每个数据的位数
    local bitsPerValue = (dlc * 8) / num

    -- 检查是否合法（16位或32位）
    if bitsPerValue ~= 16 and bitsPerValue ~= 32 then
        --print(string.format("错误：dlc=%d 和 num=%d 不合法（每个数据必须是 16 或 32 位）", dlc, num))
        return nil
    end

    -- 检查数据长度是否足够（索引从 0 开始）
    if #data + 1 < dlc then
        --print(string.format("错误：数据长度不足（需要 %d 字节，但只有 %d 字节）", dlc, #data + 1))
        return nil
    end

    local values = {}
    local pos = 0  -- 当前读取位置（从 0 开始）

    if bitsPerValue == 32 then
        -- 解析为 32 位数据（小端模式）
        for i = 1, num do
            local value = data[pos] | (data[pos+1] << 8) | (data[pos+2] << 16) | (data[pos+3] << 24)
            table.insert(values, value)
            pos = pos + 4
        end
    else
        -- 解析为 16 位数据（小端模式）
        for i = 1, num do
            local value = data[pos] | (data[pos+1] << 8)
            table.insert(values, value)
            pos = pos + 2
        end
    end

    return table.concat(values, ", ")
end
--***************************************解码编码部分**************************************************
-- 编码帧ID（11位）
function encodeFrameID(msgID, sourceMAC)
    -- bit9-6: MsgID, bit5-0: SourceMAC
    local frameID = ((msgID & 0xF) << 6) | (sourceMAC & 0x3F)
    return frameID
end

-- 编码数据部分（8字节）

function encodeData(frag, desMAC, rsRq, serviceCode, data, dlc)
    local codeData = {}
    -- Byte 0: Frag(bit7) | Unused(bit6) | DesMAC(bit5-0)
 	codeData[0] = (frag << 7) | (desMAC & 0x3F)
    -- Byte 1: RsRq(bit7) | ServiceCode(bit6-0)
	codeData[1] = (rsRq << 7) | (serviceCode & 0x7F)	

    -- Byte 2-7: DataL + DataH
			
	for i = 0, dlc - 1 do 
		codeData[i + 2]	= data[i + 1] 
	end

    return codeData
end
-- 解码帧ID
function decodeFrameID(frameID)
    local msgID = (frameID >> 6) & 0xF    -- bit9-6
    local sourceMAC = frameID & 0x3F      -- bit5-0
    return msgID, sourceMAC
end

-- 解码数据部分
function decodeData(data, dlc)
    -- Byte 0: Frag | DesMAC
    local frag = (data[0] >> 7) & 0x1
    local desMAC = data[0] & 0x3F         -- bit5-0
    -- Byte 1: RsRq | ServiceCode
    local rsRq = (data[1] >> 7) & 0x1
    local serviceCode = data[1] & 0x7F
    local receiveData = {}
    for i = 2, dlc + 1, 1 do
      receiveData[i-2] = data[i]
    end
    return frag, desMAC, rsRq, serviceCode, receiveData
end

--***************************************协议定义**************************************************
--配置信息 上位机获取以及设置
CFGMsgObjs = {
    -- System DSP 控制类
    SetChargeDischarge      = {name = "充放电设置",      bSrvcCod = 0x02, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    SetGridMode            = {name = "离并网设置",       bSrvcCod = 0x03, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    SetGridType            = {name = "并网方式设置",     bSrvcCod = 0x0F, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    
    -- 系统参数类
    SetModuleCapacity      = {name = "模块容量设置",     bSrvcCod = 0x10, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    SetVoltageGrade        = {name = "电压等级设置",     bSrvcCod = 0x11, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    SetOutputFrequency     = {name = "输出频率设置",     bSrvcCod = 0x12, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    
    -- 功率控制类
    SetActivePowerLimit    = {name = "有功功率限制",     bSrvcCod = 0x13, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    SetPowerChangeRate     = {name = "功率变化率设置",   bSrvcCod = 0x14, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    EnableLVRT            = {name = "低电压穿越使能",   bSrvcCod = 0x15, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    
    -- 电网特性类
    SetGridRecoverTime    = {name = "电网恢复延时",     bSrvcCod = 0x16, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    SetMPPTNum           = {name = "MPPT路数设置",     bSrvcCod = 0x18, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    SetGridFreqTrackHigh = {name = "频率跟踪上限",     bSrvcCod = 0x1D, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    SetGridFreqTrackLow  = {name = "频率跟踪下限",     bSrvcCod = 0x1E, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    
    -- 电压控制类
    SetGridVoltageTrackHigh = {name = "电压跟踪上限",   bSrvcCod = 0x1F, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    SetGridVoltageTrackLow  = {name = "电压跟踪下限",   bSrvcCod = 0x20, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    
    -- 无功功率类
    SetReactivePowerMode = {name = "无功控制模式",     bSrvcCod = 0x21, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    SetInvPowerFactor    = {name = "功率因数设置",     bSrvcCod = 0x22, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    SetReactivePowerPercent = {name = "无功百分比设置", bSrvcCod = 0x23, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    
    -- 通用设置类
    set10 = {name = "预留设置10",        bSrvcCod = 0x31, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    set11 = {name = "预留设置11",        bSrvcCod = 0x32, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    set12 = {name = "预留设置12",        bSrvcCod = 0x33, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    set13 = {name = "预留设置13",        bSrvcCod = 0x34, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    
    -- 调试类
    DebugVar1Addr        = {name = "调试变量地址1",    bSrvcCod = 0x69, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    DebugVar2Addr        = {name = "调试变量地址2",    bSrvcCod = 0x6A, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    DebugVar3Addr        = {name = "调试变量地址3",    bSrvcCod = 0x6B, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    DebugParam1          = {name = "调试参数1",        bSrvcCod = 0x2B, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    DebugParam2          = {name = "调试参数2",        bSrvcCod = 0x2C, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    DebugParam3          = {name = "调试参数3",        bSrvcCod = 0x2D, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    
    -- 校准类
    CalibratePanelVoltage = {name = "面板电压校准",    bSrvcCod = 0x40, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    CalibratePanelCurrentL = {name = "面板电流L校准",  bSrvcCod = 0x41, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    CalibratePanelCurrentS = {name = "面板电流S校准",  bSrvcCod = 0x42, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    CalibrateBusVoltage   = {name = "母线电压校准",    bSrvcCod = 0x43, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    CalibrateGridVoltageAB = {name = "电网AB电压校准", bSrvcCod = 0x4A, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    CalibrateGridVoltageBC = {name = "电网BC电压校准", bSrvcCod = 0x4B, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    CalibrateGridVoltageCA = {name = "电网CA电压校准", bSrvcCod = 0x4C, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    CalibrateGridCurrentA  = {name = "电网A相电流校准",bSrvcCod = 0x4D, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    CalibrateGridCurrentB  = {name = "电网B相电流校准",bSrvcCod = 0x4E, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    CalibrateGridCurrentC  = {name = "电网C相电流校准",bSrvcCod = 0x4F, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    CalibrateInvVoltageAB  = {name = "逆变AB电压校准", bSrvcCod = 0x50, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    CalibrateInvVoltageBC  = {name = "逆变BC电压校准", bSrvcCod = 0x51, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    CalibrateInvVoltageCA  = {name = "逆变CA电压校准", bSrvcCod = 0x52, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    CalibrateInvCurrentA   = {name = "逆变A相电流校准",bSrvcCod = 0x53, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    CalibrateInvCurrentB   = {name = "逆变B相电流校准",bSrvcCod = 0x54, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
    CalibrateInvCurrentC   = {name = "逆变C相电流校准",bSrvcCod = 0x55, bMsgLen = 4, bFragMsg = false, bCompleted = false, pData = nil},
}

--模拟量信息 DSP发送数据到上位机
-- 结构体大小定义
SIZE = {
    PHASE = 6,    -- _PHASE_INFO_T (3*uint16)
    LINE = 6,     -- _LINE_INFO_T (3*uint16)
    DC = 6,       -- _DC_INFO_T (3*uint16)
    MOD = 2,      -- _MOD_INFO_T (1*uint16)
    ENERGY = 4,   -- _ENERGY_INFO_T (1*uint32)
    SINGLE = 2,   -- _SINGLE_INFO_T (1*uint16)
    DBG = 6,      -- _DBG_INFO_T (3*uint16)
	UIN16 = 2,	  
}

CanAnlogMsgObjs = {
    -- 电池信息
    BatteryVoltage     = {name = "电池电压",    dataNum = 1, bSrvcCod = 0x01, bMsgLen = SIZE.MOD, pData = nil},
    BatteryCurrent     = {name = "电池电流",     dataNum = 1, bSrvcCod = 0x02, bMsgLen = SIZE.MOD, pData = nil},
    BatteryPower       = {name = "电池功率",     dataNum = 1, bSrvcCod = 0x03, bMsgLen = SIZE.MOD, pData = nil},

    -- 直流信息
    DcBusVoltage      = {name = "母线电压",      dataNum = 3, bSrvcCod = 0x04, bMsgLen = SIZE.DC, pData = nil},

    -- 交流输出
    ActivePower       = {name = "有功功率",      dataNum = 3, bSrvcCod = 0x05, bMsgLen = SIZE.PHASE, pData = nil},
    ApparentPower     = {name = "视在功率",      dataNum = 3, bSrvcCod = 0x06, bMsgLen = SIZE.PHASE, pData = nil},
    PowerFactor       = {name = "功率因数",      dataNum = 3, bSrvcCod = 0x07, bMsgLen = SIZE.PHASE, pData = nil},
    GridVoltage       = {name = "电网电压",      dataNum = 3, bSrvcCod = 0x08, bMsgLen = SIZE.LINE, pData = nil},
    OutputPhaseCurrent= {name = "输出相电流",    dataNum = 3, bSrvcCod = 0x09, bMsgLen = SIZE.PHASE, pData = nil},
    GridFrequency     = {name = "电网频率",      dataNum = 1, bSrvcCod = 0x0A, bMsgLen = SIZE.SINGLE, pData = nil},
    InvPhaseVoltage   = {name = "逆变相电压",    dataNum = 3, bSrvcCod = 0x0B, bMsgLen = SIZE.PHASE, pData = nil},
    LoadPercentage    = {name = "负载百分比",    dataNum = 3, bSrvcCod = 0x0C, bMsgLen = SIZE.PHASE, pData = nil},

    -- 其他监测数据
    AvgPowerPerMin    = {name = "每分钟平均功率", dataNum = 3, bSrvcCod = 0x0D, bMsgLen = SIZE.MOD, pData = nil},
    LeakageCurrent    = {name = "漏电流",        dataNum = 1, bSrvcCod = 0x0F, bMsgLen = SIZE.SINGLE, pData = nil},
    InductorCurrent   = {name = "电感电流",      dataNum = 3, bSrvcCod = 0x10, bMsgLen = SIZE.DBG, pData = nil},
    IgbTemperature    = {name = "IGBT温度",      dataNum = 1, bSrvcCod = 0x11, bMsgLen = SIZE.MOD, pData = nil},
    InductorTemp      = {name = "电感温度",      dataNum = 1, bSrvcCod = 0x12, bMsgLen = SIZE.MOD, pData = nil},
    DiodeTemp         = {name = "二极管温度",    dataNum = 1, bSrvcCod = 0x13, bMsgLen = SIZE.MOD, pData = nil},
    EnvTemperature    = {name = "环境温度",      dataNum = 1, bSrvcCod = 0x14, bMsgLen = SIZE.SINGLE, pData = nil},
    CumulativeEnergy  = {name = "累计发电量",    dataNum = 1, bSrvcCod = 0x15, bMsgLen = SIZE.ENERGY, pData = nil},
    DebugVar          = {name = "调试变量",      dataNum = 3, bSrvcCod = 0x1B, bMsgLen = SIZE.DBG, pData = nil},
}

CanAnlogRecvMsgObjs = {
    BatFloatVoltage    = {name = "电池浮充电压",   bSrvcCod = 0x18, bMsgLen = SIZE.PHASE, pData = nil},
    PhaseActivePower   = {name = "相有功功率",     bSrvcCod = 0x1F, bMsgLen = SIZE.PHASE, pData = nil},
    EnvTemperature     = {name = "环境温度",       bSrvcCod = 0x22, bMsgLen = SIZE.UINT16, pData = nil},
    PhaseApparentPower = {name = "相视在功率",     bSrvcCod = 0x23, bMsgLen = SIZE.PHASE, pData = nil},
    RackActivePower    = {name = "机架总有功",     bSrvcCod = 0x32, bMsgLen = SIZE.PHASE, pData = nil},
    RackApparentPower  = {name = "机架总视在功率", bSrvcCod = 0x33, bMsgLen = SIZE.PHASE, pData = nil},
}

CanCtrlMsgObjs = {
    -- 系统控制命令
    FaultClrCmd       = {name = "故障消除",       bSrvcCod = 0x10, bMsgLen = 0, pData = nil},
    MaualStartupCmd   = {name = "手动开机",       bSrvcCod = 0x11, bMsgLen = 0, pData = nil},
    MaualShutCmd      = {name = "手动关机",       bSrvcCod = 0x12, bMsgLen = 0, pData = nil},
    EmergencyShutCmd  = {name = "紧急关机",       bSrvcCod = 0x13, bMsgLen = 0, pData = nil},

    -- 电池控制命令
    BatToFloatCharge  = {name = "电池转浮充",     bSrvcCod = 0x14, bMsgLen = 0, pData = nil},
    BatToEqualCharge  = {name = "电池转均充",     bSrvcCod = 0x15, bMsgLen = 0, pData = nil},
    BatSelfTest20     = {name = "20%电池自检",    bSrvcCod = 0x16, bMsgLen = 0, pData = nil},
    BatDeepDischarge  = {name = "深度放电",       bSrvcCod = 0x17, bMsgLen = 0, pData = nil},
    BatSelfTestEnd    = {name = "电池自检结束",   bSrvcCod = 0x18, bMsgLen = 0, pData = nil},
    BatLowVoltageShut = {name = "电池低压关机",   bSrvcCod = 0x19, bMsgLen = 0, pData = nil},
    BatTrip           = {name = "电池脱扣",       bSrvcCod = 0x1A, bMsgLen = 0, pData = nil},
    GridOnOffCmd      = {name = "并离网命令",     bSrvcCod = 0x1B, bMsgLen = 0, pData = nil},
    BatColdStart      = {name = "电池冷启动",     bSrvcCod = 0x1C, bMsgLen = 0, pData = nil},

    -- 系统升级命令
    InvFlashUpdate    = {name = "逆变器固件更新", bSrvcCod = 0x21, bMsgLen = 0, pData = nil},
}
screen_can = 0
screen_config = 1
screen_control = 2
screen_analog = 3
function CFGMsgObjsReset()
	-- 系统DSP控制类
	CFGMsgObjs.SetChargeDischarge.pData       = {0x00, 0x00, 0x01, 0x00}  -- 充放电设置(默认禁止)
	CFGMsgObjs.SetGridMode.pData              = {0x01, 0x00, 0x01, 0x00}  -- 离并网设置(1离网2并网)
	CFGMsgObjs.SetGridType.pData              = {0x00, 0x00, 0x01, 0x00}  -- 并网方式(三相四线)
	
	-- 系统参数配置
	CFGMsgObjs.SetModuleCapacity.pData        = {0x32, 0x00, 0x01, 0x00}  -- 模块容量(30kW/50kW)
	CFGMsgObjs.SetVoltageGrade.pData          = {0x90, 0x01, 0x01, 0x00}  -- 电压等级(400V)
	CFGMsgObjs.SetOutputFrequency.pData       = {0x32, 0x00, 0x01, 0x00}  -- 输出频率(50Hz)
	
	-- 功率控制参数
	CFGMsgObjs.SetActivePowerLimit.pData      = {0x64, 0x00, 0x01, 0x00}  -- 有功限制(100%)
	CFGMsgObjs.SetPowerChangeRate.pData       = {0x0A, 0x00, 0x01, 0x00}  -- 功率变化率(10%/s)
	CFGMsgObjs.EnableLVRT.pData               = {0x01, 0x00, 0x01, 0x00}  -- 低穿使能(开启)
	
	-- 电网特性参数
	CFGMsgObjs.SetGridRecoverTime.pData       = {0x3C, 0x00, 0x01, 0x00}  -- 恢复延时(60s)
	CFGMsgObjs.SetMPPTNum.pData               = {0x02, 0x00, 0x01, 0x00}  -- MPPT路数(2路)
	CFGMsgObjs.SetGridFreqTrackHigh.pData     = {0x04, 0x00, 0x01, 0x00}  -- 频率上限(4Hz)
	CFGMsgObjs.SetGridFreqTrackLow.pData      = {0x04, 0x00, 0x01, 0x00}  -- 频率下限(4Hz)
	
	-- 电压跟踪范围
	CFGMsgObjs.SetGridVoltageTrackHigh.pData  = {0x04, 0x01, 0x01, 0x00}  -- 电压上限(4V)
	CFGMsgObjs.SetGridVoltageTrackLow.pData   = {0x04, 0x00, 0x01, 0x00}  -- 电压下限(4V)
	
	-- 无功功率控制
	CFGMsgObjs.SetReactivePowerMode.pData     = {0x01, 0x00, 0x01, 0x00}  -- 无功模式(功率因素)
	CFGMsgObjs.SetInvPowerFactor.pData        = {0x64, 0x00, 0x01, 0x00}  -- 功率因数(100)
	CFGMsgObjs.SetReactivePowerPercent.pData  = {0x00, 0x00, 0x01, 0x00}  -- 无功百分比(0)
	
	-- 设置参数
	CFGMsgObjs.set10.pData                    = {0x00, 0x00, 0x01, 0x00}  -- 电池容量
	CFGMsgObjs.set11.pData                    = {0x00, 0x00, 0x01, 0x00}  -- 均冲电压
	CFGMsgObjs.set12.pData                    = {0x00, 0x00, 0x01, 0x00}  -- 充电限流
	CFGMsgObjs.set13.pData                    = {0x00, 0x00, 0x01, 0x00}  -- 预留设置
	
	-- 调试参数
	CFGMsgObjs.DebugVar1Addr.pData            = {0x00, 0x00, 0x01, 0x00}  -- 调试地址1
	CFGMsgObjs.DebugVar2Addr.pData            = {0x00, 0x00, 0x01, 0x00}  -- 调试地址2
	CFGMsgObjs.DebugVar3Addr.pData            = {0x00, 0x00, 0x01, 0x00}  -- 调试地址3
	CFGMsgObjs.DebugParam1.pData              = {0x00, 0x00, 0x01, 0x00}  -- 调试参数1
	CFGMsgObjs.DebugParam2.pData              = {0x00, 0x00, 0x01, 0x00}  -- 调试参数2
	CFGMsgObjs.DebugParam3.pData              = {0x00, 0x00, 0x01, 0x00}  -- 调试参数3
	
	-- 校准参数
	CFGMsgObjs.CalibratePanelVoltage.pData    = {0x00, 0x00, 0x01, 0x00}  -- 直流电压校正
	CFGMsgObjs.CalibratePanelCurrentL.pData   = {0x00, 0x00, 0x01, 0x00}  -- 直流电流L校正
	CFGMsgObjs.CalibratePanelCurrentS.pData   = {0x00, 0x00, 0x01, 0x00}  -- 直流电流S校正
	CFGMsgObjs.CalibrateBusVoltage.pData      = {0x00, 0x00, 0x01, 0x00}  -- 母线电压校正
	CFGMsgObjs.CalibrateGridVoltageAB.pData   = {0x00, 0x00, 0x01, 0x00}  -- AB相电压校正
	CFGMsgObjs.CalibrateGridVoltageBC.pData   = {0x00, 0x00, 0x01, 0x00}  -- BC相电压校正
	CFGMsgObjs.CalibrateGridVoltageCA.pData   = {0x00, 0x00, 0x01, 0x00}  -- CA相电压校正
	CFGMsgObjs.CalibrateGridCurrentA.pData    = {0x00, 0x00, 0x01, 0x00}  -- A相电流校正
	CFGMsgObjs.CalibrateGridCurrentB.pData    = {0x00, 0x00, 0x01, 0x00}  -- B相电流校正
	CFGMsgObjs.CalibrateGridCurrentC.pData    = {0x00, 0x00, 0x01, 0x00}  -- C相电流校正
	CFGMsgObjs.CalibrateInvVoltageAB.pData    = {0x00, 0x00, 0x01, 0x00}  -- 逆变AB电压校正
	CFGMsgObjs.CalibrateInvVoltageBC.pData    = {0x00, 0x00, 0x01, 0x00}  -- 逆变BC电压校正
	CFGMsgObjs.CalibrateInvVoltageCA.pData    = {0x00, 0x00, 0x01, 0x00}  -- 逆变CA电压校正
	CFGMsgObjs.CalibrateInvCurrentA.pData     = {0x00, 0x00, 0x01, 0x00}  -- 逆变A相电流校正
	CFGMsgObjs.CalibrateInvCurrentB.pData     = {0x00, 0x00, 0x01, 0x00}  -- 逆变B相电流校正
	CFGMsgObjs.CalibrateInvCurrentC.pData     = {0x00, 0x00, 0x01, 0x00}  -- 逆变C相电流校正

	--配置量初始化
	sortitems_CFGMsgObjs = {}
	for _, v in pairs(CFGMsgObjs) do table.insert(sortitems_CFGMsgObjs, v) end
	
	table.sort(sortitems_CFGMsgObjs, function(a, b)
	    return a.bSrvcCod < b.bSrvcCod  -- 按服务码升序
	end)
	
	local num_name = 4
	local num_data = 5	
	for _, item in ipairs(sortitems_CFGMsgObjs) do
	    set_text(screen_config, num_name, item.name)
 		set_text(screen_config, num_data, pDataToHexString(item.pData))	
	    num_name = num_name + 2
 		num_data = num_data + 2	
	end
end
serviceCodeMap_CFGMsgObjs = {}
function CFGMsgObjsInit()
	CFGMsgObjsReset()
	CFGMsgObjNums = 0	
	for key, config in pairs(CFGMsgObjs) do
	    serviceCodeMap_CFGMsgObjs[config.bSrvcCod] = config
 		CFGMsgObjNums = CFGMsgObjNums + 1	
	end
end

controlIDMap_CanCtrlMsgObjs = {}
function CanCtrlMsgObjsInit()
	--控制量初始化
	sortitems_CanCtrlMsgObjs = {}
	for _, v in pairs(CanCtrlMsgObjs) do table.insert(sortitems_CanCtrlMsgObjs, v) end
	
	table.sort(sortitems_CanCtrlMsgObjs, function(a, b)
	    return a.bSrvcCod < b.bSrvcCod  -- 按服务码升序
	end)
		
	local num_name = 4
	for _, item in ipairs(sortitems_CanCtrlMsgObjs) do
	    set_text(screen_control, num_name, item.name)
 		item.ctrID = num_name + 1	
	    num_name = num_name + 2
	end


	for key, config in pairs(sortitems_CanCtrlMsgObjs) do
	    controlIDMap_CanCtrlMsgObjs[config.ctrID] = config
	end	

end

serviceCodeMap_CanAnlogMsgObjs = {}
function CanAnlogMsgObjsInit()
	--模拟量初始化
	sortitems_CanAnlogMsgObjs = {}
	for _, v in pairs(CanAnlogMsgObjs) do table.insert(sortitems_CanAnlogMsgObjs, v) end
	
	table.sort(sortitems_CanAnlogMsgObjs, function(a, b)
	    return a.bSrvcCod < b.bSrvcCod  -- 按服务码升序
	end)
		
	local num_name = 3
	for _, item in ipairs(sortitems_CanAnlogMsgObjs) do

	    set_text(screen_analog, num_name, item.name)
 		item.ctrID = num_name + 1
	    num_name = num_name + 2
		
	end

	CanAnlogMsgObjNums = 0	
	for key, config in pairs(sortitems_CanAnlogMsgObjs) do
	    serviceCodeMap_CanAnlogMsgObjs[config.bSrvcCod] = config
 		CanAnlogMsgObjNums = CanAnlogMsgObjNums + 1	
	end
end

--***************************************接收发送队列**************************************************
isOpenCanbus = false
isOpenSync = false
CAN_TxQueue = {
    queue = {},        -- 存储待发送的 CAN 报文
    maxSize = 100,     -- 队列最大长度（防止内存溢出）
    isSending = false  -- 标记是否正在发送中（避免冲突）
}
function CAN_TxQueue:enqueue(ID, ide, dlc, rtr, data)
    if #self.queue >= self.maxSize then
        return false
    end
    
    table.insert(self.queue, {
        ID = ID,
        ide = ide,
        dlc = dlc,
        rtr = rtr,
        data = data
    })
    return true
end
function CAN_TxQueue:dequeueAndSend()
    if #self.queue == 0 or self.isSending then
        return false  -- 队列为空或正在发送中
    end
    
    self.isSending = true
    local packet = table.remove(self.queue, 1)  -- 从头部取出
    -- 发送 CAN 报文
    canbus_write(0, packet.ID, packet.dlc, packet.rtr, packet.ide, packet.data)
    writeSendRecord(packet.ID, packet.ide, packet.dlc, packet.rtr, packet.data)
    	
    self.isSending = false
    return true
end

--***************************************屏幕脚本API**************************************************
--初始化函数
function on_init()	
	--canbus_open(0,125,0,0)             --打开CANBUS 接口，设备索引号0，波特率125kbps ,关闭只读模式,关闭自收发测试
	record_add(0,3,"序号;时间;方向;扩展帧;帧ID;远程帧;数据长度;数据")	
	--初始化配置变量
	CFGMsgObjsInit()
	CanCtrlMsgObjsInit()
	CanAnlogMsgObjsInit()
	
	
end


time_count = 0
--定时回调函数，系统每隔1秒钟自动调用。
function on_systick()
	time_count = time_count + 1	


end
function on_timer(timer_id)
	if timer_id == 0 and isOpenCanbus == true then
			
		CAN_TxQueue:dequeueAndSend()
	elseif timer_id == 1 and isOpenCanbus == true then
		if isOpenCanbus == 1 then
			CAN_TxQueue:enqueue(encodeFrameID(0x04, 0x01), 0x00, 0x02, 0x00, encodeData(0x00, 0x10, 0x00, 0x01, nil, 0x00))	
		end
		
	end
		
end

--用户通过触摸修改控件后，执行此回调函数。
--点击按钮控件，修改文本控件、修改滑动条都会触发此事件。
function on_control_notify(screen,control,value)

	if screen == screen_can then
			if control == 8 then
				local identifier = get_value(screen_can,16)
				local dlc = get_value(screen_can,13)
				local rtr = get_value(screen_can,10)
				local ide = 0
		 		local data = getTextData2Hex(get_text(screen_can, 14), dlc)	
				
 				CAN_TxQueue:enqueue(identifier, ide, dlc, rtr, data)	
				set_text(screen_can, 2, "1")	

			elseif control == 18 then
				if value == 1 then
 					isOpenCanbus = true	
					canbus_open(0,125,0,0)
					start_timer(0, 100, 0, 0)	--发送队列100ms取出一次数据发送
					
				else
					isOpenCanbus = false
					canbus_close(0)
					stop_timer(0)
					if isOpenSync == true then
						set_value(screen_analog, 45, 1)
						stop_timer(1)
 						isOpenSync = false	
					end

				end

			end

	elseif screen== screen_config then

		if control == 94 then 
			CFGMsgObjsReset()
		elseif control == 95 then
			
			local num_data = 5
			for _, cfgObj in pairs(sortitems_CFGMsgObjs) do
				cfgObj.pData = HexStringToPData(get_text(screen_config, num_data))
 				num_data = num_data + 2

				local ID = encodeFrameID(0x01, 0x01)
				local codeData = encodeData(0x00, 0x10, 0x01, cfgObj.bSrvcCod, cfgObj.pData, cfgObj.bMsgLen)

 				CAN_TxQueue:enqueue(ID, 0x00, cfgObj.bMsgLen + 2, 0x00, codeData)
			
			end
			
 		elseif control == 96 then	

		end


	elseif screen== screen_control then
		if control >= 5 and control <= 31 then

			ctrlObj = controlIDMap_CanCtrlMsgObjs[control]
			local ID = encodeFrameID(0x10, 0x01)
			local codeData = encodeData(0x00, 0x10, 0x00, ctrlObj.bSrvcCod, ctrlObj.pData, ctrlObj.bMsgLen)
 			CAN_TxQueue:enqueue(ID, 0x00, ctrlObj.bMsgLen + 2, 0x00, codeData)


		end




	elseif screen== screen_analog then
		if control == 45 then 
			if value == 0 then
				stop_timer(1)
 				isOpenSync = 0	
			else
				start_timer(1, 1000, 0,0)	--监控广播1s一次发送同步信号更新数据
 				isOpenSync = 1	
			end

		end
		
	end

end

function on_canbus_recv (index,identifier,dlc,rtr,ide,data)

	writeRecivedRecord(identifier, ide, dlc, rtr, data)
	local msgID, sourceMAC = decodeFrameID(identifier)
	if msgID == 0x01 then
		frag, desMAC, rsRq, serviceCode, receiveData = decodeData(data, dlc - 2)
		if rsRq == 0x00 then
			cfgObj = serviceCodeMap_CFGMsgObjs[serviceCode]
			local ID = encodeFrameID(0x01, 0x01)
			local codeData = encodeData(0x00, 0x10, 0x01, cfgObj.bSrvcCod, cfgObj.pData, cfgObj.bMsgLen)
 			CAN_TxQueue:enqueue(ID, 0x00, cfgObj.bMsgLen + 2, 0x00, codeData)

		end
	elseif msgID == 0x02 then
	elseif msgID == 0x03 then
	elseif msgID == 0x04 then

	elseif msgID == 0x05 then
 		frag, desMAC, rsRq, serviceCode, receiveData = decodeData(data, dlc - 2)
 		if rsRq == 0x01 then
			AnlogObj = serviceCodeMap_CanAnlogMsgObjs[serviceCode]
			AnlogObj.pData = receiveData		
			set_text(screen_analog, AnlogObj.ctrID, bytesToStr(AnlogObj.pData, AnlogObj.dataNum, AnlogObj.bMsgLen))		
		end	
	end
	
	
	 
end

--当画面切换时，执行此回调函数，screen为目标画面。
--function on_screen_change(screen)