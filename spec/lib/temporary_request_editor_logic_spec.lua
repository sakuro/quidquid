local TemporaryRequestEditorLogic = require("lib.temporary_request_editor_logic")

describe("TemporaryRequestEditorLogic", function()
  describe(".next_stack_multiple", function()
    it("rounds up to the next multiple when below a multiple", function()
      assert.are.equal(50, TemporaryRequestEditorLogic.next_stack_multiple(30, 50))
    end)

    it("advances to the next multiple when already at an exact multiple", function()
      assert.are.equal(100, TemporaryRequestEditorLogic.next_stack_multiple(50, 50))
    end)

    it("rounds up from a value between two multiples", function()
      assert.are.equal(100, TemporaryRequestEditorLogic.next_stack_multiple(80, 50))
    end)

    it("advances from zero to the first stack", function()
      assert.are.equal(50, TemporaryRequestEditorLogic.next_stack_multiple(0, 50))
    end)
  end)

  describe(".previous_stack_multiple", function()
    it("rounds down to zero when below a single stack", function()
      assert.are.equal(0, TemporaryRequestEditorLogic.previous_stack_multiple(30, 50))
    end)

    it("recedes to the previous multiple when already at an exact multiple", function()
      assert.are.equal(0, TemporaryRequestEditorLogic.previous_stack_multiple(50, 50))
    end)

    it("rounds down from a value between two multiples", function()
      assert.are.equal(50, TemporaryRequestEditorLogic.previous_stack_multiple(80, 50))
    end)

    it("stays at zero when already at zero", function()
      assert.are.equal(0, TemporaryRequestEditorLogic.previous_stack_multiple(0, 50))
    end)
  end)

  describe(".next_quantity and .previous_quantity", function()
    it("increments and decrements recipe craft counts by one", function()
      assert.are.equal(4, TemporaryRequestEditorLogic.next_quantity(3))
      assert.are.equal(2, TemporaryRequestEditorLogic.previous_quantity(3))
    end)

    it("does not decrement below zero", function()
      assert.are.equal(0, TemporaryRequestEditorLogic.previous_quantity(0))
    end)
  end)

  describe(".recipe_ingredients", function()
    it("converts item ingredients to requested amounts and skips fluids", function()
      assert.are.same(
        {
          { name = "iron-plate", amount = 6, quality = "rare" },
        },
        TemporaryRequestEditorLogic.recipe_ingredients({
          { type = "item", name = "iron-plate", amount = 2 },
          { type = "fluid", name = "water", amount = 10 },
        }, 3, "rare")
      )
    end)
  end)

  describe(".recipe_craft_count", function()
    it("uses the smallest complete ingredient count", function()
      assert.are.equal(
        2,
        TemporaryRequestEditorLogic.recipe_craft_count({ ["iron-plate"] = 6, ["copper-plate"] = 2 }, {
          { type = "item", name = "iron-plate", amount = 3 },
          { type = "item", name = "copper-plate", amount = 1 },
        })
      )
    end)

    it("skips an ingredient that has no request", function()
      assert.are.equal(
        2,
        TemporaryRequestEditorLogic.recipe_craft_count({ ["iron-plate"] = 6 }, {
          { type = "item", name = "iron-plate", amount = 3 },
          { type = "item", name = "copper-plate", amount = 1 },
        })
      )
    end)

    it("returns nil when no ingredient is requested", function()
      assert.is_nil(TemporaryRequestEditorLogic.recipe_craft_count({}, {
        { type = "item", name = "iron-plate", amount = 3 },
        { type = "item", name = "copper-plate", amount = 1 },
      }))
    end)
  end)

  describe(".plan_confirm", function()
    local function plan(quantity, ingredients, held, others)
      return TemporaryRequestEditorLogic.plan_confirm(quantity, ingredients, function(name, quality)
        return held[name .. ":" .. quality] or 0
      end, function(name, quality)
        return others[name .. ":" .. quality] or 0
      end)
    end

    local iron = { { name = "iron-plate", amount = 150, quality = "normal" } }

    it("removes when the entered quantity is 0, whatever is held", function()
      assert.are.equal("remove_zero", (plan(0, {}, {}, {})))
      assert.are.equal("remove_zero", (plan(0, iron, { ["iron-plate:normal"] = 80 }, {})))
    end)

    it("requests the whole quantity when nothing else requests the item", function()
      local action, requests = plan(150, iron, {}, {})

      assert.are.equal("set", action)
      assert.are.same({ { name = "iron-plate", quality = "normal", min = 150, others = 0 } }, requests)
    end)

    it("requests the quantity on top of what other requests ask for", function()
      local action, requests = plan(150, iron, { ["iron-plate:normal"] = 120 }, { ["iron-plate:normal"] = 100 })

      assert.are.equal("set", action)
      assert.are.same({ { name = "iron-plate", quality = "normal", min = 150, others = 100 } }, requests)
    end)

    it("still requests when the quantity alone is held but the sum is not", function()
      local action = plan(150, iron, { ["iron-plate:normal"] = 150 }, { ["iron-plate:normal"] = 100 })

      assert.are.equal("set", action)
    end)

    it("removes as satisfied when the sum of other requests and the quantity is held", function()
      local action, requests = plan(150, iron, { ["iron-plate:normal"] = 250 }, { ["iron-plate:normal"] = 100 })

      assert.are.equal("remove_satisfied", action)
      assert.are.same({}, requests)
    end)

    it("removes as satisfied when the quantity is held and nothing else requests the item", function()
      assert.are.equal("remove_satisfied", (plan(150, iron, { ["iron-plate:normal"] = 150 }, {})))
    end)

    it("ignores other requests of a different quality", function()
      local action, requests = plan(150, iron, { ["iron-plate:normal"] = 150 }, { ["iron-plate:rare"] = 500 })

      assert.are.equal("remove_satisfied", action)
      assert.are.same({}, requests)
    end)

    it("requests only the ingredients whose sum is not yet held", function()
      local ingredients = {
        { name = "iron-plate", amount = 6, quality = "normal" },
        { name = "copper-plate", amount = 2, quality = "normal" },
        { name = "steel-plate", amount = 4, quality = "normal" },
      }
      local action, requests = plan(
        1,
        ingredients,
        { ["iron-plate:normal"] = 6, ["copper-plate:normal"] = 5, ["steel-plate:normal"] = 4 },
        { ["copper-plate:normal"] = 2, ["steel-plate:normal"] = 1 }
      )

      assert.are.equal("set", action)
      assert.are.same({ { name = "steel-plate", quality = "normal", min = 4, others = 1 } }, requests)
    end)
  end)

  describe(".is_valid_quantity", function()
    it("rejects nil (failed to parse at all)", function()
      assert.is_false(TemporaryRequestEditorLogic.is_valid_quantity(nil))
    end)

    it("rejects a non-whole number", function()
      assert.is_false(TemporaryRequestEditorLogic.is_valid_quantity(1.5))
    end)

    it("rejects a negative whole number", function()
      assert.is_false(TemporaryRequestEditorLogic.is_valid_quantity(-1))
    end)

    it("accepts zero", function()
      assert.is_true(TemporaryRequestEditorLogic.is_valid_quantity(0))
    end)

    it("accepts a positive whole number", function()
      assert.is_true(TemporaryRequestEditorLogic.is_valid_quantity(200))
    end)
  end)

  describe(".normalize_ingredients", function()
    it("adds the type and merges entries of the same item and quality", function()
      local result = TemporaryRequestEditorLogic.normalize_ingredients({
        { name = "iron-plate", quality = "normal", amount = 2 },
        { name = "iron-plate", quality = "rare", amount = 1 },
        { name = "iron-plate", quality = "normal", amount = 3 },
      })
      assert.are.same({
        { type = "item", name = "iron-plate", quality = "normal", amount = 5 },
        { type = "item", name = "iron-plate", quality = "rare", amount = 1 },
      }, result)
    end)

    it("rejects what is not a non-empty array", function()
      assert.is_nil(TemporaryRequestEditorLogic.normalize_ingredients(nil))
      assert.is_nil(TemporaryRequestEditorLogic.normalize_ingredients({}))
    end)

    it("rejects a malformed entry and says which", function()
      local result, problem = TemporaryRequestEditorLogic.normalize_ingredients({
        { name = "iron-plate", quality = "normal", amount = 1 },
        { name = "iron-plate", quality = "normal", amount = 0 },
      })
      assert.is_nil(result)
      assert.is_truthy(problem:find("ingredients[2].amount", 1, true))
      assert.is_nil(TemporaryRequestEditorLogic.normalize_ingredients({ { name = "x", amount = 1 } }))
      assert.is_nil(
        TemporaryRequestEditorLogic.normalize_ingredients({ { name = "x", quality = "normal", amount = 1.5 } })
      )
    end)
  end)

  describe(".list_ingredients", function()
    it("scales each amount by the number of sets and keeps its quality", function()
      assert.are.same({
        { name = "iron-plate", amount = 6, quality = "rare" },
      }, TemporaryRequestEditorLogic.list_ingredients(
        { { name = "iron-plate", quality = "rare", amount = 2 } },
        3
      ))
    end)
  end)

  describe(".list_craft_count", function()
    local ingredients = {
      { name = "iron-plate", quality = "normal", amount = 2 },
      { name = "iron-plate", quality = "rare", amount = 1 },
    }

    it("takes the smallest set count among the requested ingredients", function()
      local requested = { ["iron-plate/normal"] = 9, ["iron-plate/rare"] = 3 }
      local count = TemporaryRequestEditorLogic.list_craft_count(function(name, quality)
        return requested[name .. "/" .. quality]
      end, ingredients)
      assert.are.equal(3, count)
    end)

    it("skips an ingredient with no request and gives nil when none is requested", function()
      local count = TemporaryRequestEditorLogic.list_craft_count(function(_, quality)
        return quality == "rare" and 4 or nil
      end, ingredients)
      assert.are.equal(4, count)
      assert.is_nil(TemporaryRequestEditorLogic.list_craft_count(function() end, ingredients))
    end)
  end)
end)
