---------------------------------------------------------------
--- Scripts the interfaces (the MD) run on the study PSRIO shares with them
---------------------------------------------------------------

---------------------------------------------------------------
--- Thermal plants' variable cost (CVU) per specific-consumption segment
---------------------------------------------------------------
-- The data of the MD's "CVU by segment" screen: one chart, saved as output_name .. ".json" in the
-- output path, with a layer per name below. A layer has one series per thermal plant (and per
-- scenario, where the value varies by scenario), named "<plant> | <name>", along the study's stages:
--   cvu_k        CVU of segment k                        [$/MWh]
--   width_k      width of segment k                      [% of the capacity]
--   cesp_k       specific consumption of segment k       [fuel unit/MWh]
--   fuel_price   price of the plant's fuel               [$/fuel unit]
--   transport    the plant's fuel transportation cost    [$/fuel unit]
--   om           the plant's O&M cost                    [$/MWh]
--   capacity     the plant's maximum generation          [MW]
--   fuel_code    code of the plant's fuel
--   fuels        code of each fuel, one series per fuel (its name)
--
-- CVU_k = CEsp_k x (fuel price + transport cost) + O&M. The fuel price is the scenario price
-- (cdpfue<me|se><sys>.dat) for the fuels that file lists and the price per stage otherwise.
-- PSRIO's sddp/cinte<k> uses only the price per stage, hence this script's own cinte.
-- Hourly fuel prices (hrfuelprice.dat) are not represented: one value per stage and scenario.
function thermal_segment_cost(output_name, study_index)
    if output_name == nil then
        error("THERMAL_SEGMENT_COST: output_name must not be nil");
    end

    local index = study_index or 1;
    local thermal = Thermal(index);
    local fuel = Fuel(index);
    local study = Study(index);

    -- A fuel the scenario price file lists has a price above 0 somewhere; the others come in at 0.
    local function fuel_price()
        local price = fuel.cost;
        if fuel.cost_scenarios:loaded() then
            local by_scenario = fuel.cost_scenarios:aggregate_blocks(BY_AVERAGE());
            local listed = by_scenario:aggregate_scenarios(BY_MAX()):aggregate_stages(BY_MAX()):gt(0);
            price = ifelse(listed, by_scenario, fuel.cost);
        end
        return price;
    end

    local function cinte(k, price)
        local cesp = thermal["specific_consumption_segment_" .. k];
        return cesp * (thermal.fuel_transportation_cost + price) + thermal.om_cost;
    end

    -- The registry's vectors cover every date they were given; the charts only the study's stages.
    -- The study's stages count its additional years, which the data may not reach: up to the data's last.
    local stages = study:stages();
    local function per_stage(e)
        e = e:aggregate_blocks(BY_AVERAGE());
        return e:select_stages(1, math.min(stages, e:stages()));
    end

    local chart = Chart(output_name);
    chart:set_digits(4);
    local function add(name, e)
        chart:add_line(e:add_suffix(" | " .. name));
    end

    local price = fuel_price();
    -- A fuel quantity per plant: the fuel's value added to a plant's 0, in the quantity's unit.
    local zero = thermal.fuel_transportation_cost * 0;

    for k = 1, 3 do
        add("cvu_" .. k, per_stage(cinte(k, price)));
        add("width_" .. k, per_stage(thermal["curve_segment_" .. k]));
        add("cesp_" .. k, per_stage(thermal["specific_consumption_segment_" .. k]));
    end
    add("fuel_price", per_stage(zero + price));
    add("transport", per_stage(thermal.fuel_transportation_cost));
    add("om", per_stage(thermal.om_cost));
    -- GerMax_orig exists only where PSRIO itself loaded the case; an interface's study has GerMax as typed.
    local capacity = thermal.max_generation;
    if not capacity:loaded() then
        capacity = thermal.max_generation_available;
    end
    add("capacity", per_stage(capacity));
    add("fuel_code", per_stage(zero:force_unit("") + fuel.code));
    add("fuels", fuel.code);

    chart:save_json(output_name);
end
