-- The hot loop of bullet/psp/bullet_manager.gd by hand: same steps, same results (tests/ runs both), but the bullets'
-- fields are read directly, the hit test is written out in the loop and a move is one engine call without a new vector.
-- apply.py puts this in front of the last line of the converted bullet_manager.gd.lua, so G and C are that file's.
do
  local gdn, sqrt, exp, atan2, floor, HALF_PI = gdn, math.sqrt, math.exp, math.atan2, math.floor, math.pi / 2
  local V2, set = G.v2, gdn.set
  local POS, ROT, SCALE = G.pid["Node2D.position"], G.pid["Node2D.rotation"], G.pid["Node2D.scale"]
  local STRAIGHT, HOMING, DAMPING = 0, 1, 2     -- Bullet.Move
  local NO_FX, GROW = 0, 1                      -- Bullet.Fx
  local PLAYER, ENEMY = 1, 2                    -- Affiliation.Mode
  local CELLS, CELL_SCALE, ORIGIN = 32, 1 / 32, 400   -- BulletTargets

  -- first shape of the list that the circle x, y, radius touches (BulletTarget.touches)
  local function touch(t, x, y, radius)
    local dx, dy = x - t.cx, y - t.cy
    local far = t.reach + radius
    if dx * dx + dy * dy > far * far then return false end
    if t.points.n > 0 then return t:touches_polygon(x, y, radius) end
    local hx, hy = t.hx, t.hy
    if hx == 0 and hy == 0 then return true end
    local ax, ay = t.ax, t.ay
    local lx, ly = dx * ax + dy * ay, dy * ax - dx * ay
    if lx < 0 then lx = -lx end
    if ly < 0 then ly = -ly end
    lx = lx - hx; ly = ly - hy
    if lx < 0 then lx = 0 end
    if ly < 0 then ly = 0 end
    local near = t.r + radius
    return lx * lx + ly * ly <= near * near
  end

  local function find(list, x, y, radius, skip)
    local cx, cy = floor((x + ORIGIN) * CELL_SCALE), floor((y + ORIGIN) * CELL_SCALE)
    if cx >= 0 and cy >= 0 and cx < CELLS and cy < CELLS then
      local link = list.head[cy * CELLS + cx + 1]
      if link >= 0 then
        local targets, nexts, of = list.targets, list.link_next, list.link_target
        repeat
          local t = targets[of[link + 1] + 1]
          if touch(t, x, y, radius) and not (skip.n > 0 and skip:has(t.area)) then return t end
          link = nexts[link + 1]
        until link < 0
      end
    end
    local big = list.big
    for i = 1, big.n do
      local t = big[i]
      if touch(t, x, y, radius) and not (skip.n > 0 and skip:has(t.area)) then return t end
    end
    return nil
  end
  function C:find_target(list, x, y, radius, skip) return find(list, x, y, radius, skip) end

  -- BulletTargets.add for circles, by far the most: no transform objects. Other shapes take the converted way.
  local gxform, getp, is, BIG = gdn.gxform, G.get, G.is, 96
  local Target = G.class_ref("res://bullet/psp/bullet_target.gd")
  local function cell_of(v)
    v = floor((v + ORIGIN) * CELL_SCALE)
    return v < 0 and 0 or v >= CELLS and CELLS - 1 or v
  end
  local function insert(list, t, bullet_radius)      -- BulletTargets.insert
    local index = list.count
    list.count = index + 1
    if t.reach > BIG then list.big:append(t); return end
    local far, x, y = t.reach + bullet_radius, t.cx, t.cy
    local x0, x1 = cell_of(x - far), cell_of(x + far)
    local head, nexts, of, used, links = list.head, list.link_next, list.link_target, list.used_cells, list.links
    for cy = cell_of(y - far), cell_of(y + far) do
      for c = cy * CELLS + x0 + 1, cy * CELLS + x1 + 1 do
        local first = head[c]
        if first < 0 then
          local n = list.used + 1
          used[n] = c - 1; if n > used.n then used.n = n end
          list.used = n
        end
        links = links + 1
        nexts[links] = first; of[links] = index
        if links > nexts.n then nexts.n = links; of.n = links end
        head[c] = links - 1
      end
    end
    list.links = links
  end
  local function add(list, area, bullet_radius)
    local nodes = list.shape_nodes:get(area) or list:nodes_of(area)
    for k = 1, nodes.n do
      local node = nodes[k]
      if not getp(node, "disabled") then
        local shape = getp(node, "shape")
        local targets, index = list.targets, list.count
        local t = targets[index + 1]
        if not t then t = G.new(Target); targets:append(t) end
        if shape and is(shape, "CircleShape2D") then
          local xx, xy, _, _, x, y = gxform(node._h)
          local r = getp(shape, "radius") * sqrt(xx * xx + xy * xy)
          t.cx = x; t.cy = y; t.hx = 0; t.hy = 0; t.r = r; t.reach = r
          if t.points.n > 0 then t.points = G.A{n = 0, t = "PV2"} end
        elseif is(node, "CollisionPolygon2D") then
          t:read_polygon(getp(node, "polygon"), getp(node, "global_transform"))
        else
          t:read_shape(shape, getp(node, "global_transform"))
        end
        t.area = area
        insert(list, t, bullet_radius)
      end
    end
  end
  function C:collect_breakers()
    local list, nodes = self.breakers, G.tree:get_nodes_in_group("BulletBreaker")
    list:clear()
    for k = 1, nodes.n do
      local area = nodes[k]
      if getp(area, "monitorable") then add(list, area, 8) end
    end
  end
  function C:collect_enemies()
    local list, all = self.enemies, self.game.enemy_manager:get_active_enemies()
    list:clear()
    for k = 1, all.n do
      local enemy = all[k]
      if not enemy.is_dead and getp(enemy, "monitorable") then add(list, enemy, 18) end
    end
  end

  function C:_physics_process(delta)
    self.tick = self.tick + 1
    if self.fx_running > 0 then self:update_fx(delta) end
    local active, game = self.active, self.game
    local i = active.n
    if i == 0 or not game then return nil end

    local breakers, enemies = self.breakers, self.enemies
    local has_breakers, has_enemies = false, false
    if self.enemy_side > 0 then
      self:collect_breakers()
      has_breakers = breakers.count > 0
    end
    if self.player_side > 0 then
      self:collect_enemies()
      has_enemies = enemies.count > 0
    end

    local player = game:get_player()
    local aim = player:get_global_position()
    local aim_x, aim_y = aim.x, aim.y
    local player_x, player_y, player_radius = aim_x, aim_y, 0
    local player_there = player:is_monitorable()
    if player_there then
      local nodes = breakers:nodes_of(player)
      for k = 1, nodes.n do
        local p = nodes[k]:get_global_position()
        player_radius, player_x, player_y = G.get(nodes[k]:get_shape(), "radius"), p.x, p.y
      end
    end

    local field = self.board.bullet_rect
    local left, top = field.position.x, field.position.y
    local right, bottom = left + field.size.x, top + field.size.y
    local last_damping, damping_part = -1, 0
    local breaker_heads, big_breakers = breakers.head, breakers.big.n > 0

    while i > 0 do
      local b = active[i]
      if b.is_active then
        local vx, vy, px, py = b.vx, b.vy, b.px, b.py
        local h, kind = b._h, b.move_kind
        if kind ~= STRAIGHT then
          if kind == HOMING then
            local homing = b.behaviour
            local stop, time = homing.stop_steering_after, b.steer_time + delta
            b.steer_time = time
            if stop > 0 and time >= stop then
              b.move_kind = STRAIGHT
            else
              local speed = sqrt(vx * vx + vy * vy)
              if speed > 0 then
                local tx, ty = aim_x - px, aim_y - py
                local dist = sqrt(tx * tx + ty * ty)
                if dist > 0 then tx = tx / dist; ty = ty / dist end
                local steer = homing.steer * delta
                local nx, ny = vx + (tx - vx / speed) * steer, vy + (ty - vy / speed) * steer
                local length = sqrt(nx * nx + ny * ny)
                if length > 0 then speed = speed / length end
                vx = nx * speed; vy = ny * speed
                b.vx = vx; b.vy = vy       -- b.velocity stays behind here; on_bullet_cancel, its reader, sets it
                if b.align then set(h, ROT, atan2(vy, vx) + HALF_PI) end
              end
            end
          elseif kind == DAMPING then
            local slow = b.behaviour
            local speed, threshold, goal = sqrt(vx * vx + vy * vy), slow.threshold, slow.damping_target
            if threshold > 0 and speed <= threshold then
              self:destroy(b, true)
            elseif speed > 0 then
              if slow.damping ~= last_damping then
                last_damping = slow.damping
                damping_part = 1 - exp(-last_damping * delta)
              end
              local new_speed = speed + (goal - speed) * damping_part
              local part = new_speed / speed
              vx = vx * part; vy = vy * part
              b.vx = vx; b.vy = vy
              local rest = new_speed - goal
              if threshold <= 0 and rest < 0.01 and rest > -0.01 then b.move_kind = STRAIGHT end
            end
          else
            self.delete_requested = false
            local v = b.behaviour:process_behaviour(b, delta)
            vx = v.x; vy = v.y
            b.velocity = V2(vx, vy)
            b.vx = vx; b.vy = vy
            if b.align then set(h, ROT, atan2(vy, vx) + HALF_PI) end
            if self.delete_requested then self:destroy(b, true) end
          end
        end

        local x, y = px + vx * delta, py + vy * delta
        b.px = x; b.py = y
        set(h, POS, x, y)

        local fx = b.fx_kind
        if fx ~= NO_FX then
          if fx == GROW then
            local grown = b.grow + b.grow_speed * delta
            if grown >= 1 then grown = 1; b.fx_kind = NO_FX end
            b.grow = grown
            set(h, SCALE, grown, grown)
          else
            b.fx:_process(b, delta)
          end
        end

        if (x < left or y < top or x > right or y > bottom) and not b.ignore_oob then
          self:destroy(b, false)
        elseif b.is_active then
          local side = b.affiliation
          if side == ENEMY then
            local radius = b.hit_radius * b.grow
            if has_breakers and (big_breakers or breaker_heads[floor((y + ORIGIN) * CELL_SCALE) * CELLS
                + floor((x + ORIGIN) * CELL_SCALE) + 1] ~= -1) and find(breakers, x, y, radius, b.already_hit) then
              self:hit_breaker(b)
            elseif player_there then
              local dx, dy, near = x - player_x, y - player_y, radius + player_radius
              if dx * dx + dy * dy <= near * near then
                if not b.inside_player then
                  b.inside_player = true
                  self:hit_player(b, player)
                end
              elseif b.inside_player then
                b.inside_player = false
              end
            end
          elseif has_enemies and side == PLAYER then
            local t = find(enemies, x, y, b.hit_radius * b.grow, b.already_hit)
            if t then self:hit_enemy(b, t.area) end
          end
        end
      end
      if not b.is_active then
        local n = active.n                 -- hits may have fired new bullets
        if n ~= i then active[i] = active[n] end
        active[n] = nil
        active.n = n - 1
        self:recycle(b)
      end
      i = i - 1
    end
    return nil
  end
end
