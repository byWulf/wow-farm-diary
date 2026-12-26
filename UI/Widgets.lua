-- Farm Diary: building blocks of the interface (flat dark look, no art files)
local _, ns = ...
local L = ns.L
local W = {}
ns.W = W

local floor, max, min = math.floor, math.max, math.min

W.GREEN = { 0.37, 0.83, 0.55 }
W.GOLD = { 1, 0.82, 0 }
W.CATS = {
	coin = { 1, 0.82, 0.2 }, quest = { 1, 0.55, 0.2 }, herb = { 0.38, 0.8, 0.36 }, ore = { 0.62, 0.66, 0.74 },
	leather = { 0.72, 0.48, 0.28 }, cloth = { 0.85, 0.8, 0.68 }, fish = { 0.3, 0.68, 0.9 }, gear = { 0.62, 0.42, 0.9 },
	recipe = { 0.9, 0.4, 0.62 }, goods = { 0.28, 0.72, 0.66 }, other = { 0.48, 0.48, 0.52 },
}

local BACKDROP = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }

function W.Skin(frame, r, g, b, a, edge)
	frame:SetBackdrop(BACKDROP)
	frame:SetBackdropColor(r, g, b, a or 1)
	edge = edge or 0.24
	frame:SetBackdropBorderColor(edge, edge, edge * 1.1, 1)
end

function W.Panel(parent, width, height, outer)
	local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	if width then frame:SetSize(width, height) end
	if outer then W.Skin(frame, 0.055, 0.06, 0.075, 0.96, 0.3) else W.Skin(frame, 0.09, 0.098, 0.12, 1, 0.17) end
	return frame
end

function W.Text(parent, font, align)
	local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
	text:SetJustifyH(align or "LEFT")
	text:SetWordWrap(false)
	return text
end

function W.Tooltip(frame, title, body)
	frame:HookScript("OnEnter", function(self)
		local text = type(body) == "function" and body(self) or body
		if not title and not text then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(title or text, 1, 1, 1, 1, true)
		if title and text then GameTooltip:AddLine(text, 0.8, 0.8, 0.8, true) end
		GameTooltip:Show()
	end)
	frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

---------------------------------------------------------------------------
-- Buttons
---------------------------------------------------------------------------

local function PaintButton(self)
	if self.selected then
		W.Skin(self, 0.16, 0.3, 0.23, 1, 0.3)
		self.label:SetTextColor(1, 1, 1)
	elseif not self:IsEnabled() then
		W.Skin(self, 0.09, 0.095, 0.11, 1, 0.15)
		self.label:SetTextColor(0.4, 0.4, 0.42)
	elseif self.over then
		W.Skin(self, 0.2, 0.22, 0.27, 1, 0.42)
		self.label:SetTextColor(1, 1, 1)
	else
		W.Skin(self, 0.14, 0.152, 0.185, 1, 0.26)
		self.label:SetTextColor(0.86, 0.86, 0.88)
	end
end

function W.Button(parent, text, width, height, onClick)
	local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
	button.label = W.Text(button, "GameFontHighlightSmall", "CENTER")
	button.label:SetPoint("LEFT", 6, 0)
	button.label:SetPoint("RIGHT", -6, 0)
	button.label:SetText(text)
	button:SetSize(width or max(70, floor(button.label:GetStringWidth()) + 24), height or 22)
	button:SetScript("OnEnter", function(self) self.over = true PaintButton(self) end)
	button:SetScript("OnLeave", function(self) self.over = false PaintButton(self) end)
	button:SetScript("OnEnable", PaintButton)
	button:SetScript("OnDisable", PaintButton)
	button:SetScript("OnClick", onClick)
	function button:Set(label) self.label:SetText(label) end
	function button:Select(on) self.selected = on PaintButton(self) end
	PaintButton(button)
	return button
end

function W.Close(parent, onClick)
	local button = CreateFrame("Button", nil, parent, "UIPanelCloseButton")
	button:SetSize(24, 24)
	button:SetPoint("TOPRIGHT", -3, -3)
	button:SetScript("OnClick", onClick or function() parent:Hide() end)
	return button
end

-- Opens a context menu; build(root) fills it
function W.Menu(owner, build)
	MenuUtil.CreateContextMenu(owner, function(_, root) build(root) end)
end

-- Button that shows the current choice. options() returns { { value, text }, ... }
function W.Dropdown(parent, width, options, get, set)
	local button
	button = W.Button(parent, "", width, 22, function(self)
		W.Menu(self, function(root)
			if root.SetScrollMode then root:SetScrollMode(320) end
			for _, option in ipairs(options()) do
				root:CreateRadio(option[2], function() return get() == option[1] end, function()
					set(option[1])
					button:Refresh()
				end)
			end
		end)
	end)
	button.label:SetJustifyH("LEFT")
	button.label:SetPoint("RIGHT", -18, 0)
	local arrow = button:CreateTexture(nil, "OVERLAY")
	arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow") -- (points to the right)
	arrow:SetRotation(-math.pi / 2)
	arrow:SetSize(12, 12)
	arrow:SetPoint("RIGHT", -4, 0)
	function button:Refresh()
		local value = get()
		for _, option in ipairs(options()) do
			if option[1] == value then return self:Set(option[2]) end
		end
		self:Set(tostring(value or ""))
	end
	button:Refresh()
	return button
end

function W.Check(parent, text, get, set, tip)
	local check = CreateFrame("Button", nil, parent)
	check:SetSize(20, 20)
	local box = W.Panel(check, 14, 14)
	W.Skin(box, 0.05, 0.055, 0.07, 1, 0.38)
	box:SetPoint("LEFT")
	box:EnableMouse(false)
	local mark = box:CreateTexture(nil, "OVERLAY")
	mark:SetPoint("TOPLEFT", 3, -3)
	mark:SetPoint("BOTTOMRIGHT", -3, 3)
	mark:SetColorTexture(unpack(W.GREEN))
	check.label = W.Text(check)
	check.label:SetPoint("LEFT", box, "RIGHT", 7, 0)
	check.label:SetText(text)
	check:SetWidth(22 + floor(check.label:GetStringWidth()) + 4)
	function check:Refresh() mark:SetShown(get() and true or false) end
	check:SetScript("OnClick", function(self)
		set(not get())
		self:Refresh()
	end)
	if tip then W.Tooltip(check, text, tip) end
	check:Refresh()
	return check
end

-- "-  value  +" with fixed steps
function W.Stepper(parent, width, steps, format, get, set)
	local frame = CreateFrame("Frame", nil, parent)
	frame:SetSize(width, 22)
	local value = W.Text(frame, nil, "CENTER")
	value:SetPoint("CENTER")
	local function Index()
		local current, best = get(), 1
		for index, step in ipairs(steps) do
			if math.abs(step - current) < math.abs(steps[best] - current) then best = index end
		end
		return best
	end
	local less, more
	local function Move(by)
		set(steps[max(1, min(#steps, Index() + by))])
		frame:Refresh()
	end
	less = W.Button(frame, "-", 22, 22, function() Move(-1) end)
	less:SetPoint("LEFT")
	more = W.Button(frame, "+", 22, 22, function() Move(1) end)
	more:SetPoint("RIGHT")
	function frame:Refresh()
		value:SetText(format(get()))
		local index = Index()
		less:SetEnabled(index > 1)
		more:SetEnabled(index < #steps)
	end
	frame:Refresh()
	return frame
end

function W.Edit(parent, width, onChange, hint)
	local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
	box:SetSize(width, 22)
	W.Skin(box, 0.05, 0.055, 0.07, 1, 0.26)
	box:SetFontObject("GameFontHighlightSmall")
	box:SetTextInsets(6, 6, 0, 0)
	box:SetAutoFocus(false)
	if hint then
		local text = W.Text(box, "GameFontDisableSmall")
		text:SetPoint("LEFT", 7, 0)
		text:SetText(hint)
		box:HookScript("OnTextChanged", function(self) text:SetShown(self:GetText() == "") end)
	end
	box:HookScript("OnTextChanged", function(self, user) if user and onChange then onChange(self:GetText()) end end)
	box:SetScript("OnEscapePressed", box.ClearFocus)
	box:SetScript("OnEnterPressed", box.ClearFocus)
	return box
end

---------------------------------------------------------------------------
-- List: only as many rows as fit exist, whatever the length of the data
--   columns: { { width, align, text(row), title, sort key }, ... }
---------------------------------------------------------------------------

function W.List(parent, width, height, columns, options)
	options = options or {}
	local rowHeight, head = options.rowHeight or 20, options.head and 22 or 0
	local list = W.Panel(parent, width, height)
	list.data, list.offset = {}, 0
	local visible = floor((height - head - 4) / rowHeight)
	local rows = {}

	local slider = CreateFrame("Slider", nil, list)
	slider:SetOrientation("VERTICAL")
	slider:SetPoint("TOPRIGHT", -2, -2 - head)
	slider:SetPoint("BOTTOMRIGHT", -2, 2)
	slider:SetWidth(8)
	local thumb = slider:CreateTexture(nil, "OVERLAY")
	thumb:SetColorTexture(0.36, 0.38, 0.44, 1)
	thumb:SetSize(6, 36)
	slider:SetThumbTexture(thumb)
	slider:SetMinMaxValues(0, 0)
	slider:SetValueStep(1)
	slider:SetObeyStepOnDrag(true)
	slider:SetValue(0)
	slider:SetScript("OnValueChanged", function(_, value)
		value = floor(value + 0.5)
		if value ~= list.offset then
			list.offset = value
			list:Draw()
		end
	end)
	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", function(_, delta) slider:SetValue(list.offset - delta * 3) end)

	if head > 0 then
		local x = 8
		list.titles = {}
		for index, column in ipairs(columns) do
			local title = CreateFrame("Button", nil, list)
			title:SetSize(column[1] - 6, head)
			title:SetPoint("TOPLEFT", x, 0)
			title.text = W.Text(title, "GameFontNormalSmall", column[2])
			title.text:SetAllPoints()
			title:SetScript("OnClick", function()
				if column[5] and options.onSort then options.onSort(column[5]) end
			end)
			list.titles[index], x = title, x + column[1]
		end
		local line = list:CreateTexture(nil, "ARTWORK")
		line:SetColorTexture(0.2, 0.21, 0.25, 1)
		line:SetPoint("TOPLEFT", 1, -head)
		line:SetPoint("TOPRIGHT", -1, -head)
		line:SetHeight(1)
	end

	for index = 1, visible do
		local row = CreateFrame("Button", nil, list)
		row:SetPoint("TOPLEFT", 2, -2 - head - (index - 1) * rowHeight)
		row:SetPoint("RIGHT", -12, 0)
		row:SetHeight(rowHeight)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		row.back = row:CreateTexture(nil, "BACKGROUND")
		row.back:SetAllPoints()
		row.hover = row:CreateTexture(nil, "HIGHLIGHT")
		row.hover:SetAllPoints()
		row.hover:SetColorTexture(1, 1, 1, 0.06)
		row.cells = {}
		local x = 6
		if options.icon then
			row.icon = row:CreateTexture(nil, "ARTWORK")
			row.icon:SetSize(rowHeight - 4, rowHeight - 4)
			row.icon:SetPoint("LEFT", 4, 0)
			row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			x = rowHeight + 5
		end
		for number, column in ipairs(columns) do
			local cell = W.Text(row, nil, column[2])
			cell:SetPoint("LEFT", x, 0)
			local cellWidth = column[1] - 6
			if number == 1 and options.icon then cellWidth = cellWidth - (rowHeight - 1) end
			cell:SetWidth(cellWidth)
			row.cells[number], x = cell, x + cellWidth + 6
		end
		row:SetScript("OnClick", function(self, mouse)
			if self.item and options.onClick then options.onClick(self.item, mouse, self) end
		end)
		row:SetScript("OnEnter", function(self) if self.item and options.onEnter then options.onEnter(self.item, self) end end)
		row:SetScript("OnLeave", function() GameTooltip:Hide() end)
		rows[index] = row
	end

	list.empty = W.Text(list, "GameFontDisable", "CENTER")
	list.empty:SetPoint("CENTER", 0, 0)
	list.empty:SetWidth(width - 40)
	list.empty:SetWordWrap(true)
	list.empty:SetText(options.empty or "")

	function list:Draw()
		for index, row in ipairs(rows) do
			local item = self.data[index + self.offset]
			row.item = item
			row:SetShown(item ~= nil)
			if item then
				for number, column in ipairs(columns) do row.cells[number]:SetText(column[3](item) or "") end
				if row.icon then row.icon:SetTexture(options.icon(item)) end
				local state = options.state and options.state(item)
				if state == "selected" then row.back:SetColorTexture(0.2, 0.42, 0.31, 0.75)
				elseif state == "marked" then row.back:SetColorTexture(0.42, 0.36, 0.14, 0.7)
				else row.back:SetColorTexture(1, 1, 1, (index + self.offset) % 2 == 0 and 0.022 or 0) end
			end
		end
	end

	function list:Set(data, keep)
		self.data = data
		local most = max(#data - visible, 0)
		self.offset = keep and min(self.offset, most) or 0
		slider:SetMinMaxValues(0, most)
		slider:SetValue(self.offset)
		slider:SetShown(most > 0)
		self.empty:SetShown(#data == 0)
		if self.titles then
			for index, title in ipairs(self.titles) do
				local column = columns[index]
				local mark = options.sort and options.sort() == column[5] and column[5] and " |cff5fd38d•|r" or ""
				title.text:SetText((column[4] or "") .. mark)
			end
		end
		self:Draw()
	end
	return list
end

---------------------------------------------------------------------------
-- Bar chart: data { { value, label, tip(tooltip) or nil, color or nil }, ... }, optional line
---------------------------------------------------------------------------

function W.Chart(parent, width, height, onClick)
	local chart = W.Panel(parent, width, height)
	local bars, labels = {}, {}
	local base, plot = 18, height - 18 - 16
	local topText = W.Text(chart, "GameFontDisableSmall", "RIGHT")
	topText:SetPoint("TOPRIGHT", -5, -3)
	local line = chart:CreateTexture(nil, "OVERLAY")
	line:SetColorTexture(1, 0.82, 0, 0.55)
	line:SetHeight(1)
	chart.empty = W.Text(chart, "GameFontDisable", "CENTER")
	chart.empty:SetPoint("CENTER")
	chart.empty:SetText(L.NO_DATA)

	function chart:Set(data, average)
		local top = average or 0
		for _, row in ipairs(data) do top = max(top, row[1]) end
		self.empty:SetShown(#data == 0 or top <= 0)
		topText:SetText(top > 0 and ns.MoneyShort(top) or "")
		local step = (width - 12) / max(#data, 1)
		local every = max(1, math.ceil(#data * 40 / (width - 12)))
		for index = 1, max(#data, #bars) do
			local row, bar = data[index], bars[index]
			if row and not bar then
				bar = CreateFrame("Button", nil, chart)
				bar.fill = bar:CreateTexture(nil, "ARTWORK")
				bar.fill:SetPoint("BOTTOM")
				bar.glow = bar:CreateTexture(nil, "HIGHLIGHT")
				bar.glow:SetAllPoints()
				bar.glow:SetColorTexture(1, 1, 1, 0.07)
				bar:SetScript("OnEnter", function(this)
					if not this.row or not this.row[3] then return end
					GameTooltip:SetOwner(this, "ANCHOR_TOP")
					this.row[3](GameTooltip)
					GameTooltip:Show()
				end)
				bar:SetScript("OnLeave", function() GameTooltip:Hide() end)
				bar:SetScript("OnClick", function(this) if onClick and this.row then onClick(this.row) end end)
				bars[index] = bar
				labels[index] = W.Text(chart, "GameFontDisableSmall", "CENTER")
			end
			if bar then
				bar:SetShown(row ~= nil)
				labels[index]:SetShown(row ~= nil)
				bar.row = row
			end
			if row then
				bar:ClearAllPoints()
				bar:SetPoint("BOTTOMLEFT", 6 + (index - 1) * step, base)
				bar:SetSize(step, plot)
				local share = top > 0 and max(row[1], 0) / top or 0
				bar.fill:SetSize(max(min(step - 2, 26), 1), max(share * plot, row[1] > 0 and 1 or 0.1))
				local color = row[4] or W.GREEN
				bar.fill:SetColorTexture(color[1], color[2], color[3], 0.85)
				labels[index]:ClearAllPoints()
				labels[index]:SetPoint("TOP", bar, "BOTTOM", 0, -3)
				labels[index]:SetText((index - 1) % every == 0 and row[2] or "")
			end
		end
		line:SetShown(average ~= nil and average > 0 and top > 0 and #data > 0)
		if average and top > 0 then
			line:ClearAllPoints()
			line:SetPoint("BOTTOMLEFT", 6, base + max(average, 0) / top * plot)
			line:SetWidth(width - 12)
		end
	end
	return chart
end

---------------------------------------------------------------------------
-- Dialogs: a question with a text field, a yes/no question, text to copy
---------------------------------------------------------------------------

local dialog
function W.Ask(title, text, onDone, hint)
	if not dialog then
		dialog = W.Panel(UIParent, 340, 116, true)
		dialog:SetFrameStrata("FULLSCREEN_DIALOG")
		dialog:SetPoint("CENTER", 0, 120)
		dialog:EnableMouse(true)
		dialog.title = W.Text(dialog, "GameFontNormal")
		dialog.title:SetPoint("TOPLEFT", 14, -14)
		dialog.title:SetPoint("RIGHT", -14, 0)
		dialog.box = W.Edit(dialog, 312)
		dialog.box:SetPoint("TOPLEFT", 14, -38)
		dialog.hint = W.Text(dialog, "GameFontDisableSmall")
		dialog.hint:SetPoint("TOPLEFT", 15, -64)
		dialog.hint:SetPoint("RIGHT", -14, 0)
		local function Accept()
			dialog:Hide()
			dialog.done(strtrim(dialog.box:GetText()))
		end
		dialog.box:SetScript("OnEnterPressed", Accept)
		dialog.box:SetScript("OnEscapePressed", function() dialog:Hide() end)
		local ok = W.Button(dialog, OKAY, 90, 22, Accept)
		ok:SetPoint("BOTTOMRIGHT", -14, 12)
		W.Button(dialog, CANCEL, 90, 22, function() dialog:Hide() end):SetPoint("RIGHT", ok, "LEFT", -6, 0)
	end
	dialog.done = onDone
	dialog.title:SetText(title)
	dialog.hint:SetText(hint or "")
	dialog.box:SetText(text or "")
	dialog:Show()
	dialog.box:SetFocus()
	dialog.box:HighlightText()
end

local question
function W.Confirm(text, onYes)
	if not question then
		question = W.Panel(UIParent, 340, 110, true)
		question:SetFrameStrata("FULLSCREEN_DIALOG")
		question:SetPoint("CENTER", 0, 120)
		question:EnableMouse(true)
		question.text = W.Text(question, "GameFontHighlight", "CENTER")
		question.text:SetPoint("TOPLEFT", 14, -14)
		question.text:SetPoint("BOTTOMRIGHT", -14, 42)
		question.text:SetWordWrap(true)
		W.Button(question, YES, 100, 22, function()
			question:Hide()
			question.yes()
		end):SetPoint("BOTTOMRIGHT", question, "BOTTOM", -4, 12)
		W.Button(question, NO, 100, 22, function() question:Hide() end):SetPoint("BOTTOMLEFT", question, "BOTTOM", 4, 12)
	end
	question.yes = onYes
	question.text:SetText(text)
	question:Show()
end

local copy
function W.CopyText(title, text)
	if not copy then
		copy = W.Panel(UIParent, 640, 400, true)
		copy:SetFrameStrata("FULLSCREEN_DIALOG")
		copy:SetPoint("CENTER")
		copy:EnableMouse(true)
		copy.title = W.Text(copy, "GameFontNormal")
		copy.title:SetPoint("TOPLEFT", 14, -12)
		W.Close(copy)
		local hint = W.Text(copy, "GameFontDisableSmall")
		hint:SetPoint("BOTTOMLEFT", 14, 10)
		hint:SetText(L.COPY_HINT)
		local scroll = CreateFrame("ScrollFrame", nil, copy, "UIPanelScrollFrameTemplate")
		scroll:SetPoint("TOPLEFT", 12, -34)
		scroll:SetPoint("BOTTOMRIGHT", -32, 28)
		copy.box = CreateFrame("EditBox", nil, scroll)
		copy.box:SetMultiLine(true)
		copy.box:SetFontObject("GameFontHighlightSmall")
		copy.box:SetWidth(590)
		copy.box:SetAutoFocus(false)
		copy.box:SetScript("OnEscapePressed", function() copy:Hide() end)
		scroll:SetScrollChild(copy.box)
	end
	copy.title:SetText(title)
	copy.box:SetText(text)
	copy:Show()
	copy.box:SetFocus()
	copy.box:HighlightText()
end
