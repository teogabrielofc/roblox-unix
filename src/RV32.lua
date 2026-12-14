-- RV32I — emulador de CPU RISC-V de 32 bits, em Luau puro.
-- Sem APIs do Roblox: roda igual no Studio e no Lune.
-- Memória via buffer, UART por MMIO em 0x10000000 (igual ao projeto Linux-on-Scratch).

local RV32 = {}
RV32.__index = RV32

local TWO32 = 4294967296

local function u32(v)
	return v % TWO32
end

local function s32(v)
	v = v % TWO32
	if v >= 2147483648 then
		return v - TWO32
	end
	return v
end

local function bits(v, hi, lo)
	return math.floor(v / 2 ^ lo) % 2 ^ (hi - lo + 1)
end

local function sext(v, n)
	v = v % 2 ^ n
	if v >= 2 ^ (n - 1) then
		return v - 2 ^ n
	end
	return v
end

local function mulhu(a, b)
	local a0 = a % 65536
	local a1 = math.floor(a / 65536)
	local b0 = b % 65536
	local b1 = math.floor(b / 65536)
	local t0 = a0 * b0
	local t1 = a1 * b0 + a0 * b1
	local t2 = a1 * b1
	local mid = t1 + math.floor(t0 / 65536)
	return u32(t2 + math.floor(mid / 65536))
end

local function mulh(a, b)
	local sa, sb = s32(a), s32(b)
	local h = mulhu(a, b)
	if sa < 0 then h = h - b end
	if sb < 0 then h = h - a end
	return u32(h)
end

local function mulhsu(a, b)
	local h = mulhu(a, b)
	if s32(a) < 0 then h = h - b end
	return u32(h)
end

local function divs(a, b)
	local sa, sb = s32(a), s32(b)
	if sb == 0 then return 0xffffffff end
	if sa == -2147483648 and sb == -1 then return 0x80000000 end
	local q = sa / sb
	q = q >= 0 and math.floor(q) or math.ceil(q)
	return u32(q)
end

local function rems(a, b)
	local sa, sb = s32(a), s32(b)
	if sb == 0 then return a end
	if sa == -2147483648 and sb == -1 then return 0 end
	local q = sa / sb
	q = q >= 0 and math.floor(q) or math.ceil(q)
	return u32(sa - q * sb)
end

local function divu(a, b)
	if b == 0 then return 0xffffffff end
	return math.floor(a / b)
end

local function remu(a, b)
	if b == 0 then return a end
	return a % b
end

function RV32.new(memSize)
	local self = setmetatable({}, RV32)
	self.mem = buffer.create(memSize or (1024 * 1024))
	self.ram = buffer.create(64 * 1024 * 1024)
	self.x = table.create(32, 0)
	self.pc = 0
	self.halted = false
	self.fault = nil
	self.uart = ""
	self.steps = 0
	self.csr = {}
	self.priv = 3
	self.reserve = nil
	self.mtime = 0
	self.mtimecmp = 0
	self.clint = {}
	self.kb = ""
	self.trapCount = 0
	self.lastTrapPc = nil
	self.lastCause = nil
	return self
end

function RV32:load(data, addr)
	buffer.writestring(self.mem, addr or 0, data)
end

function RV32:loadBytes(src, addr)
	buffer.copy(self.mem, addr or 0, src, 0, buffer.len(src))
end

function RV32:loadHex(hex, addr)
	local bytes = {}
	for i = 1, #hex, 2 do
		bytes[#bytes + 1] = string.char(tonumber(hex:sub(i, i + 1), 16))
	end
	self:load(table.concat(bytes), addr)
end

function RV32:reset(pc)
	self.x = table.create(32, 0)
	self.pc = pc or 0
	self.halted = false
	self.fault = nil
	self.uart = ""
	self.steps = 0
	self.csr = {}
	self.priv = 3
	buffer.fill(self.ram, 0, 0, buffer.len(self.ram))
end

local RAM_BASE = 0x80000000
local RAM_SIZE = 64 * 1024 * 1024
local UART_BASE = 0x10000000
local CLINT_BASE = 0x11000000
local SYSCON_BASE = 0x11100000

function RV32:write8(a, v)
	a = a % TWO32
	v = v % 256
	if a >= RAM_BASE and a < RAM_BASE + RAM_SIZE then
		buffer.writeu8(self.ram, a - RAM_BASE, v)
	elseif a >= UART_BASE and a < UART_BASE + 8 then
		if a == UART_BASE then
			self.uart = self.uart .. string.char(v)
		end
	elseif a >= CLINT_BASE and a < CLINT_BASE + 0x10000 then
		if a >= 0x11004000 and a < 0x11004008 then
			local i = a - 0x11004000
			local old = self.clint[i] or 0
			self.clint[i] = v
			self.mtimecmp = self.mtimecmp - old * 2 ^ (8 * i) + v * 2 ^ (8 * i)
		end
	elseif a >= SYSCON_BASE and a < SYSCON_BASE + 0x1000 then
		self.syscon = v
		self.halted = true
	elseif a < buffer.len(self.mem) then
		buffer.writeu8(self.mem, a, v)
	end
end

function RV32:read8(a)
	a = a % TWO32
	if a >= RAM_BASE and a < RAM_BASE + RAM_SIZE then
		return buffer.readu8(self.ram, a - RAM_BASE)
	elseif a >= CLINT_BASE and a < CLINT_BASE + 0x10000 then
		if a >= 0x1100bff8 and a < 0x1100c000 then
			local i = a - 0x1100bff8
			return math.floor(self.mtime / 2 ^ (8 * i)) % 256
		elseif a >= 0x11004000 and a < 0x11004008 then
			local i = a - 0x11004000
			return math.floor(self.mtimecmp / 2 ^ (8 * i)) % 256
		end
		return 0
	elseif a >= UART_BASE and a < UART_BASE + 8 then
		if a == UART_BASE + 5 then
			local kb = self.kb or ""
			return #kb > 0 and 0x61 or 0x60
		elseif a == UART_BASE then
			local kb = self.kb or ""
			if #kb > 0 then
				self.kb = kb:sub(2)
				return string.byte(kb)
			end
			return 0
		end
		return 0
	elseif a < buffer.len(self.mem) then
		return buffer.readu8(self.mem, a)
	end
	return 0
end

function RV32:read16(a)
	return self:read8(a) + self:read8(a + 1) * 256
end

function RV32:read32(a)
	return self:read8(a) + self:read8(a + 1) * 256 + self:read8(a + 2) * 65536 + self:read8(a + 3) * 16777216
end

function RV32:write16(a, v)
	self:write8(a, v % 256)
	self:write8(a + 1, math.floor(v / 256) % 256)
end

function RV32:write32(a, v)
	for i = 0, 3 do
		self:write8(a + i, math.floor(v / 2 ^ (8 * i)) % 256)
	end
end

function RV32:enterTrap(cause, tval)
	local oldpriv = self.priv
	local ms = self.csr[0x300] or 0
	if bit32.band(ms, 0x8) ~= 0 then
		ms = bit32.bor(ms, 0x80)
	end
	ms = bit32.band(ms, 0xfffffff7)
	ms = bit32.bor(bit32.band(ms, 0xffffe7ff), oldpriv * 2048)
	self.csr[0x300] = ms
	self.priv = 3
	self.csr[0x341] = self.pc
	self.csr[0x342] = cause
	self.csr[0x343] = tval or 0
	self.pc = bit32.band(self.csr[0x305] or 0, 0xfffffffc)
end

function RV32:step()
	if self.halted then
		return false
	end
	local pc = self.pc
	local mem = self.mem
	self.mtime = self.mtime + 1
	local mstatus = self.csr[0x300] or 0
	local mie = self.csr[0x304] or 0
	if self.mtimecmp > 0 and self.mtime >= self.mtimecmp then
		self.csr[0x344] = bit32.bor(self.csr[0x344] or 0, 0x80)
		if bit32.band(mie, 0x80) ~= 0 and bit32.band(mstatus, 0x8) ~= 0 then
			self:enterTrap(0x80000007, 0)
			self.steps = self.steps + 1
			return true
		end
	else
		self.csr[0x344] = bit32.band(self.csr[0x344] or 0, bit32.bnot(0x80))
	end
	if (self.csr[0x180] or 0) ~= 0 and self.priv ~= 3 then
		self.halted = true
		self.fault = string.format("MMU Sv32 necessaria (satp=0x%08x) em pc=0x%08x", self.csr[0x180], pc)
		return false
	end
	if not ((pc + 4 <= buffer.len(mem)) or (pc >= RAM_BASE and pc + 4 <= RAM_BASE + RAM_SIZE)) then
		self.halted = true
		self.fault = string.format("pc fora da memoria: 0x%08x", pc)
		return false
	end

	local instr = self:read32(pc)
	local op = bits(instr, 6, 0)
	local rd = bits(instr, 11, 7)
	local f3 = bits(instr, 14, 12)
	local rs1 = bits(instr, 19, 15)
	local rs2 = bits(instr, 24, 20)
	local f7 = bits(instr, 31, 25)
	local x = self.x
	local a = rs1 == 0 and 0 or x[rs1 + 1]
	local b = rs2 == 0 and 0 or x[rs2 + 1]
	local npc = pc + 4
	local val = nil

	if op == 0x37 then -- LUI
		val = bits(instr, 31, 12) * 4096
	elseif op == 0x17 then -- AUIPC
		val = u32(pc + bits(instr, 31, 12) * 4096)
	elseif op == 0x6f then -- JAL
		local imm = sext(bits(instr, 31, 31) * 2 ^ 20 + bits(instr, 19, 12) * 2 ^ 12
			+ bits(instr, 20, 20) * 2 ^ 11 + bits(instr, 30, 21) * 2, 21)
		val = u32(pc + 4)
		npc = u32(pc + imm)
	elseif op == 0x67 then -- JALR
		local imm = sext(bits(instr, 31, 20), 12)
		val = u32(pc + 4)
		npc = bit32.band(u32(a + imm), 0xfffffffe)
	elseif op == 0x63 then -- branches
		local imm = sext(bits(instr, 31, 31) * 2 ^ 12 + bits(instr, 7, 7) * 2 ^ 11
			+ bits(instr, 30, 25) * 2 ^ 5 + bits(instr, 11, 8) * 2, 13)
		local take = false
		if f3 == 0 then
			take = a == b
		elseif f3 == 1 then
			take = a ~= b
		elseif f3 == 4 then
			take = s32(a) < s32(b)
		elseif f3 == 5 then
			take = s32(a) >= s32(b)
		elseif f3 == 6 then
			take = a < b
		elseif f3 == 7 then
			take = a >= b
		end
		if take then
			npc = u32(pc + imm)
		end
	elseif op == 0x03 then -- loads
		local addr = u32(a + sext(bits(instr, 31, 20), 12))
		if f3 == 0 then
			val = u32(sext(self:read8(addr), 8))
		elseif f3 == 1 then
			val = u32(sext(self:read16(addr), 16))
		elseif f3 == 2 then
			val = self:read32(addr)
		elseif f3 == 4 then
			val = self:read8(addr)
		elseif f3 == 5 then
			val = self:read16(addr)
		end
	elseif op == 0x23 then -- stores
		local addr = u32(a + sext(bits(instr, 31, 25) * 2 ^ 5 + bits(instr, 11, 7), 12))
		if f3 == 0 then
			self:write8(addr, b % 256)
		elseif f3 == 1 then
			self:write8(addr, b % 256)
			self:write8(addr + 1, math.floor(b / 256) % 256)
		elseif f3 == 2 then
			for i = 0, 3 do
				self:write8(addr + i, math.floor(b / 2 ^ (8 * i)) % 256)
			end
		end
	elseif op == 0x13 then -- ALU imediato
		local imm = sext(bits(instr, 31, 20), 12)
		if f3 == 0 then
			val = u32(a + imm)
		elseif f3 == 1 then
			val = u32(bit32.lshift(a, imm % 32))
		elseif f3 == 2 then
			val = (s32(a) < imm) and 1 or 0
		elseif f3 == 3 then
			val = (a < u32(imm)) and 1 or 0
		elseif f3 == 4 then
			val = u32(bit32.bxor(a, u32(imm)))
		elseif f3 == 5 then
			local sh = imm % 32
			if f7 == 0x20 then
				val = u32(bit32.arshift(a, sh))
			else
				val = u32(bit32.rshift(a, sh))
			end
		elseif f3 == 6 then
			val = u32(bit32.bor(a, u32(imm)))
		elseif f3 == 7 then
			val = u32(bit32.band(a, u32(imm)))
		end
	elseif op == 0x33 then -- ALU registrador
		if f7 == 0x01 then
			if f3 == 0 then
				val = u32(a * b)
			elseif f3 == 1 then
				val = mulh(a, b)
			elseif f3 == 2 then
				val = mulhsu(a, b)
			elseif f3 == 3 then
				val = mulhu(a, b)
			elseif f3 == 4 then
				val = divs(a, b)
			elseif f3 == 5 then
				val = divu(a, b)
			elseif f3 == 6 then
				val = rems(a, b)
			elseif f3 == 7 then
				val = remu(a, b)
			end
			if rd ~= 0 then x[rd + 1] = val end
			self.pc = npc
			self.steps = self.steps + 1
			return true
		end
		local sh = b % 32
		if f3 == 0 then
			if f7 == 0x20 then
				val = u32(a - b)
			else
				val = u32(a + b)
			end
		elseif f3 == 1 then
			val = u32(bit32.lshift(a, sh))
		elseif f3 == 2 then
			val = (s32(a) < s32(b)) and 1 or 0
		elseif f3 == 3 then
			val = (a < b) and 1 or 0
		elseif f3 == 4 then
			val = u32(bit32.bxor(a, b))
		elseif f3 == 5 then
			if f7 == 0x20 then
				val = u32(bit32.arshift(a, sh))
			else
				val = u32(bit32.rshift(a, sh))
			end
		elseif f3 == 6 then
			val = u32(bit32.bor(a, b))
		elseif f3 == 7 then
			val = u32(bit32.band(a, b))
		end
	elseif op == 0x2f then -- AMO (extensao A)
		local funct5 = bits(instr, 31, 27)
		local addr = a
		local old = self:read32(addr)
		if funct5 == 0x02 then -- LR.W
			self.reserve = addr
			val = old
		elseif funct5 == 0x03 then -- SC.W
			if self.reserve == addr then
				self:write32(addr, b)
				val = 0
			else
				val = 1
			end
			self.reserve = nil
		else
			local r
			if funct5 == 0x00 then
				r = old + b
			elseif funct5 == 0x01 then
				r = b
			elseif funct5 == 0x04 then
				r = bit32.bxor(old, b)
			elseif funct5 == 0x0c then
				r = bit32.band(old, b)
			elseif funct5 == 0x08 then
				r = bit32.bor(old, b)
			elseif funct5 == 0x10 then
				r = (s32(old) < s32(b)) and old or b
			elseif funct5 == 0x14 then
				r = (s32(old) > s32(b)) and old or b
			elseif funct5 == 0x18 then
				r = (old < b) and old or b
			elseif funct5 == 0x1c then
				r = (old > b) and old or b
			end
			if r then
				self:write32(addr, u32(r))
			end
			val = old
		end
	elseif op == 0x0f then -- FENCE: nop
		val = nil
	elseif op == 0x73 then
		local csrAddr = bits(instr, 31, 20)
		if f3 == 0 then
			if csrAddr == 0 then -- ECALL
				local cause = self.priv == 3 and 11 or (self.priv == 1 and 9 or 8)
				self.trapCount = (self.trapCount or 0) + 1
				self.lastTrapPc = pc
				self.lastCause = cause
				self:enterTrap(cause, 0)
				self.steps = self.steps + 1
				return true
			elseif csrAddr == 1 then -- EBREAK
				self.halted = true
				self.exitCode = 0
				self.steps = self.steps + 1
				return true
			elseif csrAddr == 0x302 then -- MRET
				local ms = self.csr[0x300] or 0
				local mpp = bits(ms, 12, 11)
				local mpie = bit32.band(ms, 0x80)
				local newms = 0x80
				if mpie ~= 0 then
					newms = bit32.bor(newms, 0x8)
				end
				newms = bit32.bor(newms, self.priv * 2048)
				self.csr[0x300] = newms
				self.priv = mpp
				self.pc = self.csr[0x341] or 0
				self.steps = self.steps + 1
				return true
			elseif csrAddr == 0x102 then -- SRET
				self.pc = self.csr[0x141] or 0
				self.priv = 1
				self.steps = self.steps + 1
				return true
			elseif csrAddr == 0x105 then -- WFI
				self.pc = npc
				self.steps = self.steps + 1
				return true
			end
			self.halted = true
			self.fault = string.format("opcao de sistema desconhecida (0x%08x) em 0x%08x", instr, pc)
			return false
		end
		local old
		if csrAddr == 0xC00 then
			old = self.steps % TWO32
		elseif csrAddr == 0xC01 then
			old = self.mtime % TWO32
		elseif csrAddr == 0xC81 then
			old = math.floor(self.mtime / TWO32) % TWO32
		elseif csrAddr == 0x301 then
			old = 0x40401101
		elseif csrAddr == 0xf11 then
			old = 0xff0ff0ff
		elseif csrAddr == 0xf14 then
			old = 0
		else
			old = self.csr[csrAddr] or 0
		end
		local src = f3 >= 5 and rs1 or a
		if f3 == 1 or f3 == 5 then
			val = old
			if csrAddr == 0x136 then
				self.uart = self.uart .. tostring(src)
			elseif csrAddr == 0x137 then
				self.uart = self.uart .. string.format("%08x", src)
			elseif csrAddr == 0x138 then
				local p = (src - RAM_BASE) % RAM_SIZE
				while p < RAM_SIZE do
					local ch = buffer.readu8(self.ram, p)
					if ch == 0 then break end
					self.uart = self.uart .. string.char(ch)
					p = p + 1
				end
			elseif csrAddr == 0x139 then
				self.uart = self.uart .. string.char(src % 256)
			else
				self.csr[csrAddr] = src
			end
		elseif f3 == 2 or f3 == 6 then
			val = old
			if rs1 ~= 0 then
				self.csr[csrAddr] = bit32.bor(old, src)
			end
		elseif f3 == 3 or f3 == 7 then
			val = old
			if rs1 ~= 0 then
				self.csr[csrAddr] = bit32.band(old, bit32.bnot(src))
			end
		end
	else
		self.halted = true
		self.fault = string.format("instrucao desconhecida 0x%08x em 0x%08x", instr, pc)
		return false
	end

	if val ~= nil and rd ~= 0 then
		x[rd + 1] = u32(val)
	end
	self.pc = npc
	self.steps = self.steps + 1
	return true
end

function RV32:run(maxSteps)
	local n = 0
	local limit = maxSteps or 100000
	while not self.halted and n < limit do
		self:step()
		n = n + 1
	end
	return n
end

return RV32
