---Was alle Teile wissen muessen: die Laeden und ob man gerade einen Karton traegt.
local State = {}

---@type table<number, table>
State.shops = {}

---@type { shop: number, label: string, count: number }?
State.carrying = nil

---@param id number
---@return 'owner' | 'staff' | nil
function State.role(id)
	return State.shops[id] and State.shops[id].role
end

return State
