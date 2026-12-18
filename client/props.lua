Props = {}

---An object only this player has, without collision, at `near`.
---@return integer?
function Props.spawn(model, near)
    local hash = TR.stream.model(model)
    if not hash then return end
    local at = GetEntityCoords(near)
    local entity = CreateObjectNoOffset(hash, at.x, at.y, at.z, false, false, false)
    TR.stream.release('model', model)
    SetEntityCollision(entity, false, false)
    return entity
end

function Props.remove(entity)
    if entity and DoesEntityExist(entity) then DeleteEntity(entity) end
end
