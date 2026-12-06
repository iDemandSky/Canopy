-- The warnings a machine gives once per tree: an unknown target, and an event or tag outside the setup's lists.
const Fields = require("./Fields")

type Self = Fields.Self

-- `warn` is missing outside Roblox.
const report: (string) -> () = (warn :: any) or print

-- Unknown targets already warned about, per tree, so a bad goTo warns once.
const warnedOf: { [any]: { [string]: boolean } } = setmetatable(
	{},
	{
		__mode = "k",
	}
) :: any

const function warnUnknown(self: Self, target: string)
	local warned = warnedOf[self.tree]

	if not warned then
		warned = {}
		warnedOf[self.tree] = warned
	end

	if not warned[target] then
		warned[target] = true
		report(`Canopy: '{target}' is not in the tree, so the machine stays where it is.`)
	end
end

-- Events outside the setup's `events` already warned about, per tree.
const warnedEventOf: { [any]: { [string]: boolean } } = setmetatable(
	{},
	{
		__mode = "k",
	}
) :: any

-- Warns once per tree about an event no state handled that the setup's `events` do not list, which is likely misspelt.
const function checkEvent(self: Self, event: any)
	const events = self.tree.events

	if not events or events[event] then
		return
	end

	local warned = warnedEventOf[self.tree]

	if not warned then
		warned = {}
		warnedEventOf[self.tree] = warned
	end

	if not warned[event] then
		warned[event] = true
		report(`Canopy: '{tostring(event)}' is not one of the events given to setup.`)
	end
end

-- Tags outside the setup's `tags` already warned about, per tree.
const warnedTagOf: { [any]: { [string]: boolean } } = setmetatable(
	{},
	{
		__mode = "k",
	}
) :: any

-- Warns once per tree about a tag the setup's `tags` do not list, which is likely misspelt.
const function checkTag(self: Self, tag: string)
	const tags = self.tree.tags

	if not tags or tags[tag] then
		return
	end

	local warned = warnedTagOf[self.tree]

	if not warned then
		warned = {}
		warnedTagOf[self.tree] = warned
	end

	if not warned[tag] then
		warned[tag] = true
		report(`Canopy: '{tostring(tag)}' is not one of the tags given to setup.`)
	end
end

return table.freeze({
	report = report,
	warnUnknown = warnUnknown,
	checkEvent = checkEvent,
	checkTag = checkTag,
})
