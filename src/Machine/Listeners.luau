-- Listening to a machine after it is made. Each listener joins the hook of the same name, and the machine calls them through `hooks` as before, so a machine without listeners pays nothing on a move.
const Fields = require("./Fields")

type Self = Fields.Self
type Listener = Fields.Listener

const HOOK_NAMES = table.freeze({
	"onEnter",
	"onExit",
	"onChanged",
	"onEvent",
})

const methods = {}

-- Makes `hooks` again from the hooks given in the options and the listeners still connected. A hook without listeners is read from the given hooks, so the machine sees them as it did before anything listened.
const function rebuild(self: Self)
	const given = self.givenHooks :: any
	const listenersOf = self.listenersOf :: { [string]: { Listener } }
	const hooks: { [string]: any } = {}
	local hasListeners = false

	for _, name in HOOK_NAMES do
		const list = listenersOf[name]

		if not list or #list == 0 then
			continue
		end

		hasListeners = true

		-- A copy, so a listener that connects or disconnects another does not change the list being called.
		const current = table.clone(list)

		hooks[name] = function(...)
			const hook: ((...any) -> ())? = given[name]

			if hook then
				hook(...)
			end

			for _, listener in current do
				if listener.isConnected then
					listener.call(...)
				end
			end
		end
	end

	if not hasListeners then
		self.hooks = given
		self.givenHooks = nil
		self.listenersOf = nil

		return
	end

	self.hooks = setmetatable(
		hooks,
		{
			__index = given,
		}
	) :: any
end

-- Adds `call` to the listeners of the hook `name`, and returns the function that takes it away again.
const function listen(self: Self, name: string, call: any): () -> ()
	if type(call) ~= "function" then
		error(`Canopy: {name} takes a function.`, 3)
	end

	if not self.listenersOf then
		self.givenHooks = self.hooks
		self.listenersOf = {}
	end

	const listenersOf = self.listenersOf :: { [string]: { Listener } }
	const list = listenersOf[name] or {}
	const listener: Listener = {
		call = call,
		isConnected = true,
	}

	listenersOf[name] = list
	table.insert(list, listener)
	rebuild(self)

	return function()
		if not listener.isConnected then
			return
		end

		listener.isConnected = false

		-- The machine may have dropped every listener since, which also drops this list.
		const known = self.listenersOf
		const current = known and known[name]
		const index = current and table.find(current, listener)

		if current and index then
			table.remove(current, index)
			rebuild(self)
		end
	end
end

function methods.onEnter(self: Self, listener: any): () -> ()
	return listen(self, "onEnter", listener)
end

function methods.onExit(self: Self, listener: any): () -> ()
	return listen(self, "onExit", listener)
end

function methods.onChanged(self: Self, listener: any): () -> ()
	return listen(self, "onChanged", listener)
end

function methods.onEvent(self: Self, listener: any): () -> ()
	return listen(self, "onEvent", listener)
end

return table.freeze({
	methods = table.freeze(methods),
})
