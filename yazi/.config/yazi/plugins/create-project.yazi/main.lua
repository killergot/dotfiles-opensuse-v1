local cwd = ya.sync(function()
	return tostring(cx.active.current.cwd)
end)

local function notify(message, level)
	ya.notify({ title = "Create project", content = message, level = level, timeout = 6 })
end

return {
	entry = function()
		local parent = cwd()
		local choice = ya.which({
			cands = {
				{ on = "r", desc = "Rust (Cargo)" },
				{ on = "p", desc = "Python (uv)" },
				{ on = "c", desc = "C (Makefile)" },
				{ on = "к", desc = "Rust (Cargo)" },
				{ on = "з", desc = "Python (uv)" },
				{ on = "с", desc = "C (Makefile)" },
			},
		})
		if not choice then return end
		local kind = ({ "rust", "python", "c", "rust", "python", "c" })[choice]
		local name, event = ya.input({
			title = "New " .. kind .. " project name:",
			pos = { "top-center", y = 3, w = 50 },
		})
		if event ~= 1 or not name or name == "" then return end

		local config = os.getenv("YAZI_CONFIG_HOME")
			or ((os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/yazi")
		local output, err = Command("python3")
			:arg({ config .. "/plugins/create-project.yazi/create.py", kind, parent, name })
			:output()
		if not output then
			notify("Could not start python3: " .. tostring(err), "error")
		elseif not output.status.success then
			notify(output.stderr ~= "" and output.stderr or output.stdout, "error")
		else
			ya.emit("cd", { parent .. "/" .. name })
			notify("Created " .. kind .. " project: " .. name, "info")
		end
	end,
}
