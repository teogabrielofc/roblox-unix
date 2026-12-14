-- Roblox Unix 0.1 — terminal estilo Linux, 100% simulado em Luau.
-- LocalScript em StarterPlayerScripts. Sem WebAssembly, sem kernel real.

local Players = game:GetService("Players")

local player = Players.LocalPlayer
local RV32 = require(script.Parent:WaitForChild("RV32"))
local RunService = game:GetService("RunService")
local LinROM = script.Parent:WaitForChild("LinROM")
local LinDTB = script.Parent:WaitForChild("LinDTB")

local b64chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local b64map = {}
for i = 1, 64 do
	b64map[b64chars:sub(i, i)] = i - 1
end

local function b64decode(s)
	local n = #s
	local out = buffer.create(math.floor(n * 3 / 4) + 3)
	local o = 0
	local i = 1
	while i <= n do
		local c1 = b64map[s:sub(i, i)]
		if not c1 then break end
		local c2 = b64map[s:sub(i + 1, i + 1)] or 0
		local c3 = b64map[s:sub(i + 2, i + 2)]
		local c4 = b64map[s:sub(i + 3, i + 3)]
		buffer.writeu8(out, o, c1 * 4 + math.floor(c2 / 16))
		o = o + 1
		if c3 then
			buffer.writeu8(out, o, (c2 % 16) * 16 + math.floor(c3 / 4))
			o = o + 1
			if c4 then
				buffer.writeu8(out, o, (c3 % 4) * 64 + c4)
				o = o + 1
			end
		end
		i = i + 4
	end
	return out, o
end

local linux = { running = false, cpu = nil, seen = 0, partial = "", conn = nil, frames = 0, ready = false, readmeSent = false }

local function cleanLine(s)
	s = s:gsub("\27%[[%d;?]*[A-Za-z]", "")
	s = s:gsub("\27%][^\7]*\7", "")
	s = s:gsub("\r", "")
	return s
end

local DEMO_HEX = "b7050000938505103706001003c50500630805002320a600938515006ff01fff730010000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000048656c6c6f2066726f6d20525633324920696e7369646520526f626c6f78210a4e6f205741534d2c206e6f204c696e75783a20612043505520646520766572646164652c20656d204c7561752e0a00"
local cpu = RV32.new(65536)

local C = {
	bg = Color3.fromRGB(8, 10, 14),
	panel = Color3.fromRGB(14, 17, 24),
	fg = Color3.fromRGB(208, 216, 230),
	dim = Color3.fromRGB(105, 118, 138),
	green = Color3.fromRGB(126, 226, 148),
	cyan = Color3.fromRGB(110, 200, 255),
	red = Color3.fromRGB(255, 118, 118),
	yellow = Color3.fromRGB(255, 208, 122),
}

local FONT = Enum.Font.Code
local FSIZE = 18

-- ============ UI ============
local gui = Instance.new("ScreenGui")
gui.Name = "RobloxUnix"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 50
gui.Parent = player:WaitForChild("PlayerGui")

local frame = Instance.new("Frame")
frame.Size = UDim2.fromScale(1, 1)
frame.BackgroundColor3 = C.bg
frame.BorderSizePixel = 0
frame.Parent = gui

local bar = Instance.new("Frame")
bar.Size = UDim2.new(1, 0, 0, 34)
bar.BackgroundColor3 = C.panel
bar.BorderSizePixel = 0
bar.Parent = frame

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.new(0, 12, 0, 0)
title.Size = UDim2.new(1, -24, 1, 0)
title.Font = FONT
title.TextSize = 15
title.TextColor3 = C.dim
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "guest@roblox - ~"
title.Parent = bar

local scroll = Instance.new("ScrollingFrame")
scroll.Position = UDim2.new(0, 0, 0, 34)
scroll.Size = UDim2.new(1, 0, 1, -74)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 6
scroll.ScrollBarImageColor3 = C.dim
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.Parent = frame

local pad = Instance.new("UIPadding")
pad.PaddingLeft = UDim.new(0, 14)
pad.PaddingRight = UDim.new(0, 14)
pad.PaddingTop = UDim.new(0, 8)
pad.Parent = scroll

local layout = Instance.new("UIListLayout")
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 2)
layout.Parent = scroll

local inputRow = Instance.new("Frame")
inputRow.Size = UDim2.new(1, 0, 0, 40)
inputRow.Position = UDim2.new(0, 0, 1, -40)
inputRow.BackgroundTransparency = 1
inputRow.Parent = frame

local promptLabel = Instance.new("TextLabel")
promptLabel.Size = UDim2.new(0, 24, 1, 0)
promptLabel.Position = UDim2.new(0, 10, 0, 0)
promptLabel.BackgroundTransparency = 1
promptLabel.Font = FONT
promptLabel.TextSize = FSIZE
promptLabel.TextColor3 = C.green
promptLabel.Text = ">"
promptLabel.Parent = inputRow

local box = Instance.new("TextBox")
box.Size = UDim2.new(1, -44, 1, 0)
box.Position = UDim2.new(0, 34, 0, 0)
box.BackgroundTransparency = 1
box.Font = FONT
box.TextSize = FSIZE
box.TextColor3 = C.fg
box.PlaceholderText = ""
box.Text = ""
box.ClearTextOnFocus = false
box.TextXAlignment = Enum.TextXAlignment.Left
box.Parent = inputRow

local lineCount = 0

local function out(text, color)
	if text == nil then text = "" end
	if text == "" then text = " " end
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Size = UDim2.new(1, 0, 0, 0)
	lbl.AutomaticSize = Enum.AutomaticSize.Y
	lbl.Font = FONT
	lbl.TextSize = FSIZE
	lbl.TextColor3 = color or C.fg
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextYAlignment = Enum.TextYAlignment.Top
	lbl.TextWrapped = true
	lbl.Text = text
	lbl.LayoutOrder = lineCount
	lineCount += 1
	lbl.Parent = scroll
	task.defer(function()
		task.wait()
		scroll.CanvasPosition = Vector2.new(0, scroll.AbsoluteCanvasSize.Y)
	end)
end

local function focus()
	task.defer(function()
		if box.Parent then
			box:CaptureFocus()
		end
	end)
end

-- ============ FS ============
local function F(content)
	return { kind = "file", content = content or "" }
end

local function D(children)
	return { kind = "dir", children = children or {} }
end

local fsRoot = D({
	bin = D({}),
	dev = D({ null = F(""), zero = F("") }),
	etc = D({
		hostname = F("roblox\n"),
		["os-release"] = F("NAME=\"Roblox Linux\"\nVERSION=\"7.3.4\"\nID=roblox\nPRETTY_NAME=\"Roblox GNU/Linux 7.3.4\"\n"),
		passwd = F("root:x:0:0:root:/root:/bin/luau\nguest:x:1000:1000:guest:/home/guest:/bin/luau\n"),
		motd = F("Bem-vindo ao Roblox Linux 7.3.4 (Luau).\nDigite 'help' para ver os comandos.\n"),
	}),
	home = D({
		guest = D({
			["README.txt"] = F("Este sistema roda inteiro dentro de um LocalScript do Roblox.\nNao ha kernel, nao ha WebAssembly: tudo e uma simulacao em Luau.\n"),
			["notas.txt"] = F("ideias:\n- terminal com pipes\n- editor de texto\n- salvar o disco no DataStore\n"),
			projetos = D({}),
		}),
	}),
	proc = D({
		version = F("Linux version 7.3.4-roblox (luau@studio) #1 SMP PREEMPT_DYNAMIC Luau aarch64 GNU/Linux\n"),
		cpuinfo = F("processor	: 0\nmodel name	: Luau VM\ncpu MHz		: 60 (frames por segundo)\nbogomips	: 120.00\n"),
		meminfo = F("MemTotal:       2097152 kB\nMemFree:        1048576 kB\nBuffers:          65536 kB\n"),
	}),
	tmp = D({}),
	usr = D({ bin = D({}), share = D({}) }),
	var = D({ log = D({ syslog = F("boot: ok\ninit: ok\nluau: ok\n") }) }),
})

local cwd = { "home", "guest" }

local function splitPath(p)
	local out = {}
	for seg in p:gmatch("[^/]+") do
		out[#out + 1] = seg
	end
	return out
end

local function resolve(path)
	if path == nil or path == "" then
		return { table.unpack(cwd) }
	end
	if path == "~" then
		return { "home", "guest" }
	end
	if path:sub(1, 1) == "~" then
		path = "/home/guest" .. path:sub(2)
	end
	local segs
	if path:sub(1, 1) == "/" then
		segs = {}
	else
		segs = { table.unpack(cwd) }
	end
	for _, s in ipairs(splitPath(path)) do
		if s == "." then
			-- nada
		elseif s == ".." then
			if #segs > 0 then
				table.remove(segs)
			end
		else
			segs[#segs + 1] = s
		end
	end
	return segs
end

local function getNode(segs)
	local node = fsRoot
	for _, s in ipairs(segs) do
		if node.kind ~= "dir" then
			return nil
		end
		node = node.children[s]
		if not node then
			return nil
		end
	end
	return node
end

local function displayPath()
	local p = "/" .. table.concat(cwd, "/")
	if p == "/home/guest" then
		return "~"
	end
	if p:sub(1, 12) == "/home/guest/" then
		return "~" .. p:sub(12)
	end
	return p
end

local function updatePrompt()
	title.Text = "guest@roblox - " .. displayPath()
end

-- ============ parser ============
local function tokenize(line)
	local tokens = {}
	local i = 1
	while i <= #line do
		local c = line:sub(i, i)
		if c:match("%s") then
			i += 1
		elseif c == "\"" or c == "'" then
			local q = c
			local j = i + 1
			local buf = {}
			while j <= #line and line:sub(j, j) ~= q do
				if line:sub(j, j) == "\\" and j < #line then
					j += 1
				end
				buf[#buf + 1] = line:sub(j, j)
				j += 1
			end
			tokens[#tokens + 1] = table.concat(buf)
			i = j + 1
		else
			local j = i
			while j <= #line and not line:sub(j, j):match("%s") do
				j += 1
			end
			tokens[#tokens + 1] = line:sub(i, j - 1)
			i = j
		end
	end
	return tokens
end

local function readFile(path)
	local node = getNode(resolve(path))
	if not node then
		return nil, "No such file or directory"
	end
	if node.kind == "dir" then
		return nil, "Is a directory"
	end
	return node.content
end

local history = {}
local commands = {}

-- ============ comandos ============
commands.help = function()
	return table.concat({
		"Comandos (todos simulados em Luau):",
		"  ls [dir]          lista arquivos        cd [dir]       troca de pasta",
		"  pwd               caminho atual         cat <arq>      mostra arquivo",
		"  echo <txt>        imprime texto         mkdir <dir>    cria pasta",
		"  touch <arq>       cria arquivo vazio    rm [-r] <alvo> apaga",
		"  cp <a> <b>        copia                 mv <a> <b>     move",
		"  grep <pad> [arq]  procura texto         wc [arq]       conta linhas/palavras",
		"  head/tail [-n N]  inicio/fim            sort           ordena linhas",
		"  whoami hostname uname [-a] date uptime ps free df",
		"  neofetch          sistema em ASCII      history        comandos digitados",
		"  clear             limpa a tela         man <cmd>      ajuda de um comando",
		"",
		"CPU RV32I (emulador RISC-V real, feito em Luau):",
		"  linux             boota o Linux 6.1.14 de verdade (RISC-V nommu)",
		"  run               liga a CPU e executa o binario de demo",
		"  step [n]          executa n instrucoes   reset         reseta a CPU",
		"  regs              registradores          mem <addr> <len>  hexdump",
		"",
		"Extras:  echo oi > a.txt   |   cat a.txt >> b.txt   |   cat a.txt | grep oi",
	}, "\n")
end

commands.clear = function()
	return "__CLEAR__"
end

commands.cls = commands.clear

commands.pwd = function()
	return "/" .. table.concat(cwd, "/")
end

commands.ls = function(args)
	local long = false
	local target = nil
	for _, a in ipairs(args) do
		if a == "-l" or a == "-la" or a == "-al" then
			long = true
		elseif a:sub(1, 1) ~= "-" then
			target = a
		end
	end
	local segs = resolve(target or ".")
	local node = getNode(segs)
	if not node then
		return "ls: cannot access '" .. (target or ".") .. "': No such file or directory", true
	end
	if node.kind == "file" then
		return target or "."
	end
	local names = {}
	for name in pairs(node.children) do
		names[#names + 1] = name
	end
	table.sort(names)
	if long then
		local lines = {}
		for _, name in ipairs(names) do
			local n = node.children[name]
			local perm = n.kind == "dir" and "drwxr-xr-x" or "-rw-r--r--"
			lines[#lines + 1] = perm .. "  guest  " .. name
		end
		return table.concat(lines, "\n")
	end
	return table.concat(names, "   ")
end

commands.cd = function(args)
	local target = args[1] or "~"
	local segs = resolve(target)
	local node = getNode(segs)
	if not node then
		return "cd: " .. target .. ": No such file or directory", true
	end
	if node.kind ~= "dir" then
		return "cd: " .. target .. ": Not a directory", true
	end
	cwd = segs
	return nil
end

commands.cat = function(args, stdin)
	if #args == 0 then
		if stdin then
			return stdin
		end
		return "cat: falta operando", true
	end
	local parts = {}
	for _, a in ipairs(args) do
		local content, err = readFile(a)
		if not content then
			return "cat: " .. a .. ": " .. err, true
		end
		parts[#parts + 1] = content
	end
	return table.concat(parts)
end

commands.echo = function(args)
	return table.concat(args, " ")
end

commands.mkdir = function(args)
	local path = args[#args]
	if not path then
		return "mkdir: falta operando", true
	end
	local segs = resolve(path)
	if #segs == 0 then
		return "mkdir: já existe", true
	end
	local parent = getNode({ table.unpack(segs, 1, #segs - 1) })
	local name = segs[#segs]
	if not parent or parent.kind ~= "dir" then
		return "mkdir: cannot create directory '" .. path .. "': No such file or directory", true
	end
	if parent.children[name] then
		return "mkdir: cannot create directory '" .. path .. "': File exists", true
	end
	parent.children[name] = D()
	return nil
end

commands.touch = function(args)
	local path = args[1]
	if not path then
		return "touch: falta operando", true
	end
	local segs = resolve(path)
	local parent = getNode({ table.unpack(segs, 1, #segs - 1) })
	local name = segs[#segs]
	if not parent or parent.kind ~= "dir" then
		return "touch: cannot touch '" .. path .. "': No such file or directory", true
	end
	if not parent.children[name] then
		parent.children[name] = F("")
	end
	return nil
end

commands.rm = function(args)
	local recursive = false
	local targets = {}
	for _, a in ipairs(args) do
		if a == "-r" or a == "-rf" or a == "-fr" then
			recursive = true
		elseif a:sub(1, 1) ~= "-" then
			targets[#targets + 1] = a
		end
	end
	if #targets == 0 then
		return "rm: falta operando", true
	end
	local msgs = {}
	for _, t in ipairs(targets) do
		local segs = resolve(t)
		if t == "." or t == ".." then
			msgs[#msgs + 1] = "rm: recusado: '" .. t .. "'"
		elseif #segs == 0 then
			msgs[#msgs + 1] = "rm: recusado: apagar a raiz? isso é um jogo, não um servidor"
		else
			local parent = getNode({ table.unpack(segs, 1, #segs - 1) })
			local name = segs[#segs]
			local node = parent and parent.children[name]
			if not node then
				msgs[#msgs + 1] = "rm: cannot remove '" .. t .. "': No such file or directory"
			elseif node.kind == "dir" and not recursive then
				msgs[#msgs + 1] = "rm: cannot remove '" .. t .. "': Is a directory"
			else
				parent.children[name] = nil
			end
		end
	end
	if #msgs > 0 then
		return table.concat(msgs, "\n"), true
	end
	return nil
end

commands.cp = function(args)
	local src, dst = args[1], args[2]
	if not src or not dst then
		return "cp: falta operando", true
	end
	local node = getNode(resolve(src))
	if not node then
		return "cp: cannot stat '" .. src .. "': No such file or directory", true
	end
	local dsegs = resolve(dst)
	local dnode = getNode(dsegs)
	if dnode and dnode.kind == "dir" then
		local name = src:match("([^/]+)$") or src
		dnode.children[name] = node
		return nil
	end
	local parent = getNode({ table.unpack(dsegs, 1, #dsegs - 1) })
	if not parent or parent.kind ~= "dir" then
		return "cp: alvo inválido: " .. dst, true
	end
	parent.children[dsegs[#dsegs]] = node
	return nil
end

commands.mv = function(args)
	local src, dst = args[1], args[2]
	if not src or not dst then
		return "mv: falta operando", true
	end
	local segs = resolve(src)
	local node = getNode(segs)
	if not node then
		return "mv: cannot stat '" .. src .. "': No such file or directory", true
	end
	local dsegs = resolve(dst)
	local dnode = getNode(dsegs)
	local name = segs[#segs]
	if dnode and dnode.kind == "dir" then
		dnode.children[name] = node
	else
		local parent = getNode({ table.unpack(dsegs, 1, #dsegs - 1) })
		if not parent or parent.kind ~= "dir" then
			return "mv: alvo inválido: " .. dst, true
		end
		parent.children[dsegs[#dsegs]] = node
	end
	local parent2 = getNode({ table.unpack(segs, 1, #segs - 1) })
	if parent2 and parent2 ~= dnode then
		parent2.children[name] = nil
	end
	return nil
end

commands.grep = function(args, stdin)
	local pattern = args[1]
	if not pattern then
		return "grep: falta padrão", true
	end
	local text = stdin
	if args[2] then
		local content, err = readFile(args[2])
		if not content then
			return "grep: " .. args[2] .. ": " .. err, true
		end
		text = content
	end
	if not text then
		return "grep: sem entrada", true
	end
	local hits = {}
	for line in (text .. "\n"):gmatch("(.-)\n") do
		if line:find(pattern, 1, true) then
			hits[#hits + 1] = line
		end
	end
	return table.concat(hits, "\n")
end

local function readInput(args, stdin)
	if args[1] then
		local content, err = readFile(args[1])
		if not content then
			return nil, err
		end
		return content
	end
	return stdin
end

commands.wc = function(args, stdin)
	local text = readInput(args, stdin)
	if not text then
		return "wc: sem entrada", true
	end
	local lines = 0
	for _ in (text .. "\n"):gmatch("(.-)\n") do
		lines += 1
	end
	local words = 0
	for _ in text:gmatch("%S+") do
		words += 1
	end
	-- a última linha "extra" do \n não conta
	lines -= 1
	return string.format("%d %d %d", lines, words, #text)
end

local function takeLines(args, stdin, fromEnd)
	local n = 10
	local file = nil
	local i = 1
	while i <= #args do
		if args[i] == "-n" then
			n = tonumber(args[i + 1]) or 10
			i += 2
		else
			file = args[i]
			i += 1
		end
	end
	local text = file and readFile(file) or stdin
	if not text then
		return "sem entrada", true
	end
	local lines = {}
	for line in (text .. "\n"):gmatch("(.-)\n") do
		lines[#lines + 1] = line
	end
	if #lines > 0 and lines[#lines] == "" then
		table.remove(lines)
	end
	local picked = {}
	if fromEnd then
		for k = math.max(1, #lines - n + 1), #lines do
			picked[#picked + 1] = lines[k]
		end
	else
		for k = 1, math.min(n, #lines) do
			picked[#picked + 1] = lines[k]
		end
	end
	return table.concat(picked, "\n")
end

commands.head = function(args, stdin)
	return takeLines(args, stdin, false)
end

commands.tail = function(args, stdin)
	return takeLines(args, stdin, true)
end

commands.sort = function(args, stdin)
	local text = readInput(args, stdin)
	if not text then
		return "sort: sem entrada", true
	end
	local lines = {}
	for line in (text .. "\n"):gmatch("(.-)\n") do
		if line ~= "" then
			lines[#lines + 1] = line
		end
	end
	table.sort(lines)
	return table.concat(lines, "\n")
end

commands.uniq = function(args, stdin)
	local text = readInput(args, stdin)
	if not text then
		return "uniq: sem entrada", true
	end
	local outLines = {}
	local last = nil
	for line in (text .. "\n"):gmatch("(.-)\n") do
		if line ~= "" and line ~= last then
			outLines[#outLines + 1] = line
		end
		last = line
	end
	return table.concat(outLines, "\n")
end

commands.whoami = function()
	return "guest"
end

commands.hostname = function()
	local content = readFile("/etc/hostname")
	local name = (content or "roblox"):gsub("%s+$", "")
	return name
end

commands.uname = function(args)
	for _, a in ipairs(args) do
		if a == "-a" then
			return "Linux roblox 7.3.4-roblox #1 SMP PREEMPT_DYNAMIC Luau aarch64 GNU/Linux"
		end
	end
	return "Linux"
end

commands.date = function()
	return os.date("%a %b %d %H:%M:%S UTC %Y")
end

commands.uptime = function()
	local s = math.floor(os.clock())
	return string.format(" %02d:%02d:%02d up %d min,  1 user,  load average: 0.00, 0.00, 0.00",
		math.floor(s / 3600), math.floor(s / 60) % 60, s % 60, math.floor(s / 60))
end

commands.ps = function()
	return table.concat({
		"  PID TTY      STAT   TIME COMMAND",
		"    1 ?        Ss     0:01 /sbin/init",
		"    2 ?        S      0:00 [kthreadd]",
		"   41 ?        S      0:00 [luau_gc]",
		"  128 ttyS0    Ss     0:00 -luaush (terminal)",
		"  129 ttyS0    R+     0:00 ps",
	}, "\n")
end

commands.free = function()
	return table.concat({
		"              total        used        free      shared  buff/cache   available",
		"Mem:           2048         512        1024          64         512        1536",
		"Swap:             0           0           0",
	}, "\n")
end

commands.df = function()
	return table.concat({
		"Filesystem      Size  Used Avail Use% Mounted on",
		"/dev/luau0      256M   64M  192M  25% /",
		"tmpfs            64M     0   64M   0% /tmp",
	}, "\n")
end

commands.neofetch = function()
	return [==[
        __
       /  \      guest@roblox
      /    \     --------------
     |  ()  |    OS: Roblox Linux 7.3.4 (Luau)
      \    /     Kernel: 7.3.4-roblox
       \__/      Shell: luaush 1.0
                 Terminal: ttyS0
                 CPU: Luau VM @ 60 fps
                 Memory: 512M / 2048M
                 Uptime: desde que você entrou
]==]
end

commands.history = function()
	local lines = {}
	for i, h in ipairs(history) do
		lines[#lines + 1] = string.format("%4d  %s", i, h)
	end
	if #lines == 0 then
		return "(vazio)"
	end
	return table.concat(lines, "\n")
end

commands.man = function(args)
	local name = args[1]
	if not name then
		return "O que você quer saber? use: man <comando>", true
	end
	if commands[name] then
		return "man: " .. name .. " — comando do luaush (simulado). Veja 'help' para a lista."
	end
	return "man: nada encontrado para '" .. name .. "'", true
end

commands.sudo = function()
	return "guest não está no arquivo sudoers. Esse incidente será reportado (mentira).", true
end

commands.exit = function()
	return "não tem saída. clique no X do Roblox.", true
end

-- ============ CPU RV32I ============
local function bootCpu()
	cpu:reset(0)
	cpu:loadHex(DEMO_HEX, 0)
	return cpu
end

commands.run = function()
	bootCpu()
	local n = cpu:run(200000)
	local lines = {}
	lines[#lines + 1] = string.format("rv32: %d instrucoes, halted=%s, pc=0x%08x", n, tostring(cpu.halted), cpu.pc)
	if cpu.fault then
		lines[#lines + 1] = "rv32: fault: " .. cpu.fault
	end
	if #cpu.uart > 0 then
		lines[#lines + 1] = ""
		lines[#lines + 1] = cpu.uart:gsub("%s+$", "")
	end
	return table.concat(lines, "\n")
end

commands.regs = function()
	if cpu.steps == 0 and not cpu.halted then
		return "rv32: CPU parada. use 'run' ou 'step'.", true
	end
	local lines = {}
	for i = 0, 31 do
		lines[#lines + 1] = string.format("x%-2d = 0x%08x", i, cpu.x[i + 1] or 0)
	end
	lines[#lines + 1] = string.format("pc  = 0x%08x", cpu.pc)
	return table.concat(lines, "\n")
end

commands.mem = function(args)
	local addr = tonumber(args[1] or "0") or 0
	local len = tonumber(args[2] or "64") or 64
	local lines = {}
	for row = 0, math.floor((len - 1) / 16) do
		local base = addr + row * 16
		local hexs, chars = {}, {}
		for i = 0, 15 do
			local a = base + i
			if a + 1 <= buffer.len(cpu.mem) then
				local v = buffer.readu8(cpu.mem, a)
				hexs[#hexs + 1] = string.format("%02x", v)
				chars[#chars + 1] = (v >= 32 and v < 127) and string.char(v) or "."
			else
				hexs[#hexs + 1] = "  "
				chars[#chars + 1] = " "
			end
		end
		lines[#lines + 1] = string.format("%08x  %s  %s", base, table.concat(hexs, " "), table.concat(chars))
	end
	return table.concat(lines, "\n")
end

commands.step = function(args)
	local n = tonumber(args[1] or "1") or 1
	if cpu.steps == 0 and not cpu.halted then
		bootCpu()
	end
	for _ = 1, n do
		if cpu.halted then
			break
		end
		cpu:step()
	end
	return string.format("pc=0x%08x x10=0x%08x halted=%s", cpu.pc, cpu.x[11], tostring(cpu.halted))
end

commands.reset = function()
	bootCpu()
	return "rv32: CPU resetada, pc=0x00000000"
end

-- ============ Linux ============
local function linuxPump(n)
	local cpu = linux.cpu
	if not cpu then
		return
	end
	local done = 0
	while done < n and not cpu.halted do
		cpu:step()
		done = done + 1
	end
	local new = cpu.uart:sub(linux.seen + 1)
	if #new > 0 then
		linux.seen = #cpu.uart
		new = linux.partial .. new
		local lines = {}
		for line in (new .. "\n"):gmatch("(.-)\n") do
			lines[#lines + 1] = line
		end
		linux.partial = table.remove(lines) or ""
		for _, line in ipairs(lines) do
			out(cleanLine(line), C.fg)
		end
	end
	linux.frames = linux.frames + 1
	if linux.frames % 20 == 0 then
		gui:SetAttribute("LinuxSteps", cpu.steps)
		gui:SetAttribute("LinuxPC", cpu.pc)
		gui:SetAttribute("LinuxUart", #cpu.uart)
		gui:SetAttribute("LinuxFault", tostring(cpu.fault))
		gui:SetAttribute("LinuxPriv", cpu.priv)
	end
	if not linux.ready and cpu.uart:find("~ # ", 1, true) then
		linux.ready = true
	end
	if linux.ready and not linux.readmeSent then
		linux.readmeSent = true
		cpu.kb = (cpu.kb or "") .. "printf '\\n---\\nRoblox Unix 0.3 - port para Roblox (Luau) do projeto Linux-On-Scratch (Its-Jakey).\\nKernel: Linux 6.1.14mini-rv32ima. DTB: mini-rv32ima (cnlohr). CPU: RV32IMA reescrita em Luau.\\n' >> readme.txt\n"
	end
	if cpu.halted then
		linux.running = false
		gui:SetAttribute("LinuxBoot", "done")
		if linux.conn then
			linux.conn:Disconnect()
			linux.conn = nil
		end
		if cpu.syscon then
			out("[linux] syscon 0x" .. string.format("%02x", cpu.syscon), C.yellow)
		elseif cpu.fault then
			out("[linux] fault: " .. tostring(cpu.fault), C.red)
		else
			out("[linux] parou", C.yellow)
		end
	end
end

local function startLinux()
	if linux.running then
		return "linux: ja esta rodando", true
	end
	local cpu = RV32.new(1024 * 1024)
	local rom, romLen = b64decode(LinROM.Value)
	buffer.copy(cpu.ram, 0, rom, 0, romLen)
	local dtb, dtbLen = b64decode(LinDTB.Value)
	local dtbPtr = 64 * 1024 * 1024 - dtbLen - 192
	buffer.copy(cpu.ram, dtbPtr, dtb, 0, dtbLen)
	cpu.pc = 0x80000000
	cpu.x[11] = 0
	cpu.x[12] = 0x80000000 + dtbPtr
	gui:SetAttribute("DbgRom", string.format("%d/%08x", romLen, buffer.readu32(rom, 0)))
	gui:SetAttribute("DbgDtb", string.format("%d/%08x", dtbLen, buffer.readu32(dtb, 0)))
	gui:SetAttribute("DbgPtr", string.format("%08x", dtbPtr))
	linux.cpu = cpu
	linux.seen = 0
	linux.partial = ""
	linux.frames = 0
	linux.ready = false
	linux.readmeSent = false
	linux.running = true
	gui:SetAttribute("LinuxBoot", "running")
	gui:SetAttribute("LinuxSteps", 0)
	linux.conn = RunService.Heartbeat:Connect(function()
		if linux.running then
			linuxPump(110000)
		end
	end)
	return "linux: bootando RISC-V Linux 6.1.14 (64MB, 110k instr/frame). Pode levar alguns minutos.", nil
end

commands.linux = function()
	return startLinux()
end

-- ============ engine ============
local function runCommand(name, args, stdin)
	local fn = commands[name]
	if not fn then
		return "luaush: " .. name .. ": comando não encontrado", true
	end
	local ok, res, isErr = pcall(fn, args, stdin)
	if not ok then
		return "luaush: erro: " .. tostring(res), true
	end
	return res, isErr
end

local function execute(rawLine)
	local line = rawLine:match("^%s*(.-)%s*$")
	if line == "" then
		return
	end
	history[#history + 1] = line

	local stages = {}
	for part in line:gmatch("([^|]+)") do
		stages[#stages + 1] = part
	end

	local stdin = nil
	for idx, stage in ipairs(stages) do
		local tokens = tokenize(stage)
		local mode, target = nil, nil
		for k = 1, #tokens do
			if tokens[k] == ">" or tokens[k] == ">>" then
				mode = tokens[k]
				target = tokens[k + 1]
				table.remove(tokens, k + 1)
				table.remove(tokens, k)
				break
			end
		end
		if #tokens == 0 then
			return
		end
		local name = tokens[1]
		table.remove(tokens, 1)
		local result, isErr = runCommand(name, tokens, stdin)

		if result == "__CLEAR__" then
			for _, child in ipairs(scroll:GetChildren()) do
				if child:IsA("TextLabel") then
					child:Destroy()
				end
			end
			lineCount = 0
			return
		end

		if mode and target then
			local segs = resolve(target)
			local parent = getNode({ table.unpack(segs, 1, #segs - 1) })
			local fname = segs[#segs]
			if not parent or parent.kind ~= "dir" then
				out(mode .. ": " .. target .. ": diretório inválido", C.red)
				return
			end
			local existing = parent.children[fname]
			local content = result or ""
			if mode == ">>" and existing and existing.kind == "file" then
				existing.content = existing.content .. content .. "\n"
			else
				parent.children[fname] = F(content .. "\n")
			end
		elseif idx == #stages then
			if result and result ~= "" then
				out(result, isErr and C.red or C.fg)
			end
		else
			stdin = result or ""
		end
	end
	updatePrompt()
end

-- ============ input ============
box.FocusLost:Connect(function(enterPressed)
	local text = box.Text
	box.Text = ""
	if enterPressed and text:match("%S") then
		if linux.running and linux.cpu then
			if linux.ready then
				linux.cpu.kb = (linux.cpu.kb or "") .. text .. "\n"
			else
				out("linux: ainda bootando, espera aparecer o prompt ~ #", C.yellow)
			end
		else
			out(displayPath() .. " > " .. text, C.green)
			execute(text)
		end
	end
	focus()
end)

frame.InputBegan:Connect(function(inputObject)
	if inputObject.UserInputType == Enum.UserInputType.MouseButton1
		or inputObject.UserInputType == Enum.UserInputType.Touch then
		focus()
	end
end)

-- ============ boot ============
updatePrompt()

task.spawn(function()
	local boot = {
		"[    0.000000] Roblox Linux 7.3.4 (Luau) booting...",
		"[    0.041222] CPU: Luau VM @ 60 fps",
		"[    0.088401] Memory: 2048M (DataModel)",
		"[    0.150002] Montando ext4 em / ...",
		"[    0.220118] Iniciando init...",
	}
	for _, l in ipairs(boot) do
		out(l, C.dim)
		task.wait(0.12)
	end
	out("", C.fg)
	out("Roblox Linux 7.3.4  guest@roblox  ttyS0", C.cyan)
	out("login: guest (automático)", C.dim)
	out("", C.fg)
	local motd = readFile("/etc/motd")
	if motd then
		out(motd:gsub("%s+$", ""), C.yellow)
	end
	out("", C.fg)
	out("CPU RV32I montada em 0x00000000. Digite 'run'.", C.green)
	out("", C.fg)
	focus()
end)
