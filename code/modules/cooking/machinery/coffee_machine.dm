///Standard temperature of coffee made by the coffee machines. About 90° Celcius
#define STANDARD_COFFEE_TEMPERATURE 363.15

///Base type for all coffee makers.
ABSTRACT_TYPE(/obj/structure/machinery/coffeemaker)
	name = "coffeemaker"
	desc = "A Modello 3 Coffeemaker that brews coffee and holds it at the perfect temperature of 90° Celcius."
	icon = 'icons/obj/machinery/coffeemaker.dmi'
	icon_state = "coffeemaker_nopot_nocart"
	active_power_usage = 1 KILO WATTS
	var/pitcher_overlay_prefix = "coffeemaker_pot"
	var/obj/item/reagent_containers/glass/beaker/pitcher/coffeepot = null
	/// Pitcher to install when a fresh machine spawns outside mapload.
	var/initial_pitcher = null
	var/brewing = FALSE
	var/brew_time = 20 SECONDS
	var/speed = 1
	var/brew_timer
	var/list/steam_position = list(-6, 0, 0)

	// Generic coffee maker vars, determining storage of condiments and cups
	/// The number of cups left
	var/coffee_cups = 0
	var/max_coffee_cups = 15
	///The type of coffee cup to store, by default, in the coffee machine
	var/initial_cup = /obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen
	/// The amount of sugar packets left
	var/sugar_packs = 0
	var/max_sugar_packs = 10
	/// The amount of sweetener packets left
	var/sweetener_packs = 0
	var/max_sweetener_packs = 10
	/// The amount of creamer packets left
	var/creamer_packs = 0
	var/max_creamer_packs = 10
	/// Returned supplies retain their item state. Stock counters track the machine's initial reserve.
	var/list/returned_supplies = list()

	/// Whether a mapped instance of this coffee maker should persist its normal stock between rounds.
	var/persistent_stock = FALSE
	var/persistent_stock_hint = "This coffee maker's supplies, installed cartridge and remaining charges, and empty pitcher carry over between rounds aboard the SCCV Horizon."
	/// Original map identity used to associate this machine with its persistent stock.
	var/tmp/persistent_stock_id
	/// Saved stock supplied by the persistence type before atom initialization.
	var/tmp/list/persistent_stock_content

	//Cartridge Coffee Vars
	/// The coffee cartridge to make coffee from. In the future, coffee grounds are like printer ink.
	var/obj/item/coffee_cartridge/cartridge = null
	/// The type path to instantiate for the coffee cartridge the device initially comes with, eg. /obj/item/coffee_cartridge
	var/initial_cartridge = null

	//STATIC UI VARIABLES
	var/static/radial_brew = image(icon = 'icons/mob/screen/radial_coffee.dmi', icon_state = "radial_brew")
	var/static/radial_eject_pot = image(icon = 'icons/mob/screen/radial_coffee.dmi', icon_state = "radial_eject_pot")
	var/static/radial_eject_cartridge = image(icon = 'icons/mob/screen/radial_coffee.dmi', icon_state = "radial_eject_cartridge")
	var/static/radial_take_cup = image(icon = 'icons/mob/screen/radial_coffee.dmi', icon_state = "radial_take_cup")
	var/static/radial_take_sugar = image(icon = 'icons/mob/screen/radial_coffee.dmi', icon_state = "radial_take_sugar")
	var/static/radial_take_sweetener = image(icon = 'icons/mob/screen/radial_coffee.dmi', icon_state = "radial_take_sweetener")
	var/static/radial_take_creamer = image(icon = 'icons/mob/screen/radial_coffee.dmi', icon_state = "radial_take_creamer")

/obj/structure/machinery/coffeemaker/Initialize(mapload)
	. = ..()
	var/pitcher_type = initial_pitcher
	if(mapload && !pitcher_type)
		pitcher_type = /obj/item/reagent_containers/glass/beaker/pitcher
	if(islist(persistent_stock_content))
		restore_stock(persistent_stock_content)
		if("pitcher" in persistent_stock_content)
			var/saved_pitcher = persistent_stock_content["pitcher"]
			if(saved_pitcher == FALSE)
				pitcher_type = null
			else if(istext(saved_pitcher))
				var/saved_pitcher_type = text2path(saved_pitcher)
				if(ispath(saved_pitcher_type, /obj/item/reagent_containers/glass/beaker/pitcher) && !is_abstract(saved_pitcher_type))
					pitcher_type = saved_pitcher_type
		persistent_stock_content = null
	else if(initial_cartridge)
		cartridge = new initial_cartridge(src)
	if(pitcher_type)
		coffeepot = new pitcher_type(src)
	update_icon()

/obj/structure/machinery/coffeemaker/proc/save_stock()
	return list(
		"cartridge" = cartridge?.save_coffee_cartridge(),
		"pitcher" = coffeepot ? "[coffeepot.type]" : FALSE,
		"cups" = coffee_cups + count_returned_supplies(initial_cup),
		"sugar" = sugar_packs + count_returned_supplies(/obj/item/reagent_containers/food/condiment/small/packet/sugar),
		"sweetener" = sweetener_packs + count_returned_supplies(/obj/item/reagent_containers/food/condiment/small/packet/phenyltame),
		"creamer" = creamer_packs + count_returned_supplies(/obj/item/reagent_containers/food/condiment/small/packet/cream)
	)

/obj/structure/machinery/coffeemaker/proc/restore_stock(list/stock)
	cartridge = restore_coffee_cartridge(stock["cartridge"], src)
	coffee_cups = restore_supply_count(stock["cups"], max_coffee_cups)
	sugar_packs = restore_supply_count(stock["sugar"], max_sugar_packs)
	sweetener_packs = restore_supply_count(stock["sweetener"], max_sweetener_packs)
	creamer_packs = restore_supply_count(stock["creamer"], max_creamer_packs)

/obj/structure/machinery/coffeemaker/proc/restore_supply_count(amount, capacity)
	if(!isnum(amount))
		return 0
	return clamp(round(amount), 0, capacity)

/obj/structure/machinery/coffeemaker/Destroy()
	if(brew_timer)
		deltimer(brew_timer)
	QDEL_NULL(coffeepot)
	QDEL_NULL(cartridge)
	QDEL_LIST(returned_supplies)
	return ..()

/obj/structure/machinery/coffeemaker/Exited(atom/movable/gone, direction)
	. = ..()
	if(gone == coffeepot)
		coffeepot = null
		update_icon()
	if(gone == cartridge)
		cartridge = null
		update_icon()
	if(!QDELETED(src) && (gone in returned_supplies))
		returned_supplies -= gone
		SSicon_update.add_to_queue(src)

/obj/structure/machinery/coffeemaker/get_persistence_hint()
	if(persistent_stock_id)
		return persistence_hint(persistent_stock_hint, /singleton/persistent_type/generic/horizon_coffee_stock::stock_expiration_days, refreshes_each_round = TRUE)
	return ..()

/obj/structure/machinery/coffeemaker/update_icon()
	. = ..()
	ClearOverlays()
	var/list/overlays = overlay_checks()
	AddOverlays(overlays)

/obj/structure/machinery/coffeemaker/proc/overlay_checks()
	. = list()
	if(coffeepot)
		if(istype(coffeepot, /obj/item/reagent_containers/glass/beaker/pitcher/bluespace))
			. += "[pitcher_overlay_prefix]_bluespace"
		else
			. += "[pitcher_overlay_prefix]_[coffeepot.reagents.total_volume ? "full" : "empty"]"
	if(cartridge)
		. += "coffeemaker_cartidge"
	return .

/obj/structure/machinery/coffeemaker/proc/replace_pot(mob/living/user, obj/item/reagent_containers/glass/beaker/pitcher/new_coffeepot)
	if(!user)
		return FALSE
	if(coffeepot)
		user.put_in_hands(coffeepot)
	if(new_coffeepot)
		coffeepot = new_coffeepot
		balloon_alert(user, "replaced pot")
	update_icon()
	return TRUE

/obj/structure/machinery/coffeemaker/attack_hand(mob/user)
	. = ..()
	if (.)
		return
	return interact(user)

/obj/structure/machinery/coffeemaker/interact(mob/user)
	ui_interact(user)
	//wires.interact(user)

/obj/structure/machinery/coffeemaker/attackby(obj/item/attacking_item, mob/user, list/modifiers)
	. = ..()
	if(. || panel_open)
		return TRUE

	if (istype(attacking_item, /obj/item/reagent_containers/glass/beaker/pitcher) && !is_abstract(attacking_item) && attacking_item.is_open_container())
		var/obj/item/reagent_containers/glass/beaker/pitcher/new_pot = attacking_item
		. = TRUE //no afterattack
		user.remove_from_mob(new_pot)
		new_pot.forceMove(src)
		replace_pot(user, new_pot)
		update_icon()
		return TRUE //no afterattack

	if(istype(attacking_item, /obj/item/reagent_containers/food/drinks/takeaway_cup) && !is_abstract(attacking_item))
		var/obj/item/reagent_containers/food/drinks/takeaway_cup/new_cup = attacking_item
		if(!istype(new_cup, initial_cup))
			balloon_alert(user, "brand conflict detected!")
			return TRUE
		if(new_cup.reagents.total_volume > 0)
			balloon_alert(user, "the cup must be empty!")
			return TRUE
		return restock_supply(user, new_cup, initial_cup, coffee_cups, max_coffee_cups)

	if(istype(attacking_item, /obj/item/reagent_containers/food/condiment/small/packet/sugar))
		return restock_packet(user, attacking_item, /obj/item/reagent_containers/food/condiment/small/packet/sugar, sugar_packs, max_sugar_packs)

	if(istype(attacking_item, /obj/item/reagent_containers/food/condiment/small/packet/phenyltame))
		return restock_packet(user, attacking_item, /obj/item/reagent_containers/food/condiment/small/packet/phenyltame, sweetener_packs, max_sweetener_packs)

	if(istype(attacking_item, /obj/item/reagent_containers/food/condiment/small/packet/cream))
		return restock_packet(user, attacking_item, /obj/item/reagent_containers/food/condiment/small/packet/cream, creamer_packs, max_creamer_packs)

/obj/structure/machinery/coffeemaker/proc/try_brew(mob/user)
	if(brewing)
		return FALSE
	if(!coffeepot)
		balloon_alert(user, "no coffeepot inside!")
		return FALSE
	if(stat & (NOPOWER|BROKEN))
		balloon_alert(user, "machine unpowered!")
		return FALSE
	if(coffeepot.reagents.total_volume >= coffeepot.reagents.maximum_volume)
		balloon_alert(user, "the coffeepot is already full!")
		return FALSE
	return TRUE

/obj/structure/machinery/coffeemaker/ui_interact(mob/user)
	. = ..()
	if(brewing || (isAI(user) && (stat & NOPOWER)))
		return

	var/list/options = list()

	if(coffeepot)
		options["Eject Pot"] = radial_eject_pot

	if(cartridge)
		options["Eject Cartridge"] = radial_eject_cartridge

	options["Brew"] = radial_brew //brew is always available as an option, when the machine is unable to brew the player is told by balloon alerts whats exactly wrong

	if(coffee_cups || count_returned_supplies(initial_cup))
		options["Take Cup"] = radial_take_cup

	if(sugar_packs || count_returned_supplies(/obj/item/reagent_containers/food/condiment/small/packet/sugar))
		options["Take Sugar"] = radial_take_sugar

	if(sweetener_packs || count_returned_supplies(/obj/item/reagent_containers/food/condiment/small/packet/phenyltame))
		options["Take Sweetener"] = radial_take_sweetener

	if(creamer_packs || count_returned_supplies(/obj/item/reagent_containers/food/condiment/small/packet/cream))
		options["Take Creamer"] = radial_take_creamer

	var/choice

	if(length(options) == 1)
		choice = options[1]
	else
		choice = show_radial_menu(user, src, options, require_near = !isAI(user))
	// post choice verification
	if(brewing || (isAI(user) ? (stat & NOPOWER) : !in_range(src, user)))
		return

	switch(choice)
		if("Brew")
			brew(user)
		if("Eject Pot")
			eject_pot(user)
		if("Eject Cartridge")
			eject_cartridge(user)
		if("Take Cup")
			take_cup(user)
		if("Take Sugar")
			take_sugar(user)
		if("Take Sweetener")
			take_sweetener(user)
		if("Take Creamer")
			take_creamer(user)

/obj/structure/machinery/coffeemaker/proc/eject_pot(mob/user)
	if(coffeepot)
		replace_pot(user)

/obj/structure/machinery/coffeemaker/proc/eject_cartridge(mob/user)
	if(cartridge)
		replace_cartridge(user)

/obj/structure/machinery/coffeemaker/proc/count_returned_supplies(supply_type)
	. = 0
	for(var/obj/item/supply as anything in returned_supplies)
		if(istype(supply, supply_type))
			.++

/obj/structure/machinery/coffeemaker/proc/restock_supply(mob/user, obj/item/supply, supply_type, reserve, capacity)
	if(reserve + count_returned_supplies(supply_type) >= capacity)
		balloon_alert(user, "compartment full!")
		return TRUE
	if(!user.unEquip(supply, target = src) || supply.loc != src)
		return TRUE
	returned_supplies += supply
	update_icon()
	return TRUE

/obj/structure/machinery/coffeemaker/proc/restock_packet(mob/user, obj/item/reagent_containers/food/condiment/small/packet/pack, supply_type, reserve, capacity)
	if(!length(pack.reagents.reagent_volumes))
		balloon_alert(user, "the pack must be full!")
		return TRUE
	var/expected_volume = 0
	for(var/reagent_type in pack.reagents_to_add)
		var/amount = pack.reagents_to_add[reagent_type]
		var/stored_amount = pack.reagents.reagent_volumes[reagent_type]
		if(!stored_amount || stored_amount < amount)
			balloon_alert(user, "the pack must be full!")
			return TRUE
		expected_volume += amount
	if(pack.reagents.total_volume != expected_volume)
		balloon_alert(user, "the pack has been refilled!")
		return TRUE
	return restock_supply(user, pack, supply_type, reserve, capacity)

/// Dispense a returned item first. Return the remaining reserve for this supply.
/obj/structure/machinery/coffeemaker/proc/dispense_supply(mob/user, supply_type, reserve, empty_message)
	var/obj/item/supply = locate(supply_type) in returned_supplies
	if(!supply)
		if(!reserve)
			balloon_alert(user, empty_message)
			return reserve
		supply = new supply_type(get_turf(src))
		reserve--
	user.put_in_hands(supply)
	SSicon_update.add_to_queue(src)
	return reserve

/obj/structure/machinery/coffeemaker/proc/take_cup(mob/user)
	coffee_cups = dispense_supply(user, initial_cup, coffee_cups, "no cups left!")

/obj/structure/machinery/coffeemaker/proc/take_sugar(mob/user)
	sugar_packs = dispense_supply(user, /obj/item/reagent_containers/food/condiment/small/packet/sugar, sugar_packs, "no sugar left!")

/obj/structure/machinery/coffeemaker/proc/take_sweetener(mob/user)
	sweetener_packs = dispense_supply(user, /obj/item/reagent_containers/food/condiment/small/packet/phenyltame, sweetener_packs, "no sweetener left!")

/obj/structure/machinery/coffeemaker/proc/take_creamer(mob/user)
	creamer_packs = dispense_supply(user, /obj/item/reagent_containers/food/condiment/small/packet/cream, creamer_packs, "no creamer left!")

/obj/structure/machinery/coffeemaker/proc/replace_cartridge(mob/living/user, obj/item/coffee_cartridge/new_cartridge)
	if(!user)
		return FALSE
	if(cartridge)
		user.put_in_hands(cartridge)
	if(new_cartridge)
		cartridge = new_cartridge
	update_icon()
	return TRUE

/obj/structure/machinery/coffeemaker/proc/operate_for(time, silent = FALSE)
	brewing = TRUE
	brew_timer = addtimer(CALLBACK(src, PROC_REF(stop_operating)), time / speed, TIMER_STOPPABLE)
	if(!particles)
		particles = new /particles/smoke/steam/mild
		particles.position = steam_position
	particles.spawning = /particles/smoke/steam/mild::spawning
	update_use_power(POWER_USE_ACTIVE)
	if(!silent)
		playsound(src, 'sound/machines/coffeemaker_brew.ogg', 20, vary = TRUE)

/obj/structure/machinery/coffeemaker/proc/stop_operating()
	if(brew_timer)
		deltimer(brew_timer)
		brew_timer = null
	brewing = FALSE
	if(particles)
		particles.spawning = 0
	update_use_power(POWER_USE_IDLE)

/obj/structure/machinery/coffeemaker/power_change()
	. = ..()
	if(brewing && (stat & (NOPOWER | BROKEN)))
		stop_operating()

/obj/structure/machinery/coffeemaker/proc/brew(mob/user)
	power_change()
	return try_brew(user)

ABSTRACT_TYPE(/obj/structure/machinery/coffeemaker/cartridge)

/obj/structure/machinery/coffeemaker/cartridge/attackby(obj/item/attacking_item, mob/user, list/modifiers)
	. = ..()
	if(. || !istype(attacking_item, /obj/item/coffee_cartridge) || is_abstract(attacking_item))
		return
	if(user.unEquip(attacking_item, target = src) && attacking_item.loc == src)
		replace_cartridge(user, attacking_item)
		balloon_alert(user, "added cartridge")
	return TRUE

/obj/structure/machinery/coffeemaker/cartridge/try_brew(mob/user)
	if(!..())
		return FALSE
	if(!cartridge)
		balloon_alert(user, "no coffee cartridge inserted!")
		return FALSE
	if(cartridge.charges < 1)
		balloon_alert(user, "coffee cartridge empty!")
		return FALSE
	return TRUE

/obj/structure/machinery/coffeemaker/cartridge/brew(mob/user)
	if(!..())
		return FALSE
	operate_for(brew_time)
	for(var/drink as anything in cartridge.drink_type)
		var/amount = cartridge.drink_type[drink]
		coffeepot.reagents.add_reagent(drink, amount, temperature = STANDARD_COFFEE_TEMPERATURE)
	cartridge.charges--
	update_icon()
	return TRUE

/obj/structure/machinery/coffeemaker/cartridge/standard
	name = "coffeemaker"
	desc = "A Modello 3 Coffeemaker that brews coffee and holds it at the perfect temperature of 90° Celcius. Made by Piccionaia Home Appliances, a known subsidiary of Getmore Corporation."
	persistent_stock = TRUE

/obj/structure/machinery/coffeemaker/grinder
	name = "Impressa coffeemaker"
	desc = "A Piccionaia Impressa Modello 5 coffeemaker with a grinder for dried coffee beans."
	icon_state = "coffeemaker_impressa"
	pitcher_overlay_prefix = "pot"
	initial_cup = /obj/item/reagent_containers/food/drinks/takeaway_cup/idris
	brew_time = 15 SECONDS
	steam_position = list(-2, 1, 0)
	persistent_stock = TRUE
	persistent_stock_hint = "Dried beans, supplies, and the empty pitcher left in this coffee maker carry over between rounds aboard the SCCV Horizon."
	var/bean_capacity = 10
	var/const/coffee_yield_per_ground = 5
	var/list/obj/item/reagent_containers/food/snacks/grown/coffee_beans = list()

/obj/structure/machinery/coffeemaker/grinder/Destroy()
	QDEL_LIST(coffee_beans)
	return ..()

/obj/structure/machinery/coffeemaker/grinder/Exited(atom/movable/gone, direction)
	. = ..()
	if(!QDELETED(src) && (gone in coffee_beans))
		coffee_beans -= gone
		update_icon()

/obj/structure/machinery/coffeemaker/grinder/overlay_checks()
	. = ..()
	var/stocked_cups = coffee_cups + count_returned_supplies(initial_cup)
	if(stocked_cups > 0)
		var/stack_level = 1
		if(stocked_cups > max_coffee_cups * 2 / 3)
			stack_level = 3
		else if(stocked_cups >= max_coffee_cups / 3)
			stack_level = 2
		. += "cups_[stack_level]"
	if(sugar_packs || count_returned_supplies(/obj/item/reagent_containers/food/condiment/small/packet/sugar))
		. += "extras_1"
	if(creamer_packs || count_returned_supplies(/obj/item/reagent_containers/food/condiment/small/packet/cream))
		. += "extras_2"
	if(sweetener_packs || count_returned_supplies(/obj/item/reagent_containers/food/condiment/small/packet/phenyltame))
		. += "extras_3"
	if(length(coffee_beans))
		. += length(coffee_beans) >= 0.7 * bean_capacity ? "grinder_full" : "grinder_half"

/obj/structure/machinery/coffeemaker/grinder/feedback_hints(mob/user, distance, is_adjacent)
	. = ..()
	. += SPAN_NOTICE("The hopper contains [length(coffee_beans)] of [bean_capacity] scoops of dried coffee beans.")

/obj/structure/machinery/coffeemaker/grinder/attackby(obj/item/attacking_item, mob/user, list/modifiers)
	. = ..()
	if(. || !istype(attacking_item, /obj/item/reagent_containers/food/snacks/grown) || is_abstract(attacking_item))
		return
	var/obj/item/reagent_containers/food/snacks/grown/bean = attacking_item
	if(!(bean.seed?.kitchen_tag in list("coffee", "richcoffee")))
		return
	if(!bean.dry)
		balloon_alert(user, "the beans must be dried!")
		return TRUE
	if(!has_coffee_grounds(bean))
		balloon_alert(user, "there are no grounds to brew!")
		return TRUE
	if(length(coffee_beans) >= bean_capacity)
		balloon_alert(user, "the hopper is full!")
		return TRUE
	if(user.unEquip(bean, target = src) && bean.loc == src)
		coffee_beans += bean
		balloon_alert(user, "added coffee beans")
		update_icon()
	return TRUE

/obj/structure/machinery/coffeemaker/grinder/proc/has_coffee_grounds(obj/item/reagent_containers/food/snacks/grown/bean)
	return bean.reagents.has_reagent(/singleton/reagent/nutriment/coffeegrounds) || bean.reagents.has_reagent(/singleton/reagent/nutriment/darkcoffeegrounds)

/obj/structure/machinery/coffeemaker/grinder/try_brew(mob/user)
	if(!..())
		return FALSE
	if(!length(coffee_beans))
		balloon_alert(user, "no coffee beans added!")
		return FALSE
	return TRUE

/obj/structure/machinery/coffeemaker/grinder/brew(mob/user)
	if(!..())
		return FALSE

	var/datum/reagents/pitcher_reagents = coffeepot.reagents
	var/pitcher_space = REAGENTS_FREE_SPACE(pitcher_reagents)

	var/list/beans_to_grind = list()
	var/total_grounds = 0
	var/rich_grounds = 0
	for(var/obj/item/reagent_containers/food/snacks/grown/bean as anything in coffee_beans)
		beans_to_grind += bean
		var/bean_rich_grounds = REAGENT_VOLUME(bean.reagents, /singleton/reagent/nutriment/darkcoffeegrounds)
		rich_grounds += bean_rich_grounds
		total_grounds += bean_rich_grounds + REAGENT_VOLUME(bean.reagents, /singleton/reagent/nutriment/coffeegrounds)
		if(total_grounds * coffee_yield_per_ground >= pitcher_space)
			break
	if(total_grounds <= 0)
		balloon_alert(user, "no coffee grounds!")
		return FALSE

	var/brew_volume = min(pitcher_space, total_grounds * coffee_yield_per_ground)
	playsound(get_turf(src), 'sound/machines/blender.ogg', 5, FALSE, SHORT_RANGE_SOUND_EXTRARANGE, frequency = rand(59655, 63345))
	operate_for(brew_time)
	var/target_volume = pitcher_reagents.total_volume + brew_volume
	for(var/obj/item/reagent_containers/food/snacks/grown/bean as anything in beans_to_grind)
		for(var/reagent_type in bean.reagents.reagent_volumes)
			if(reagent_type == /singleton/reagent/nutriment/coffeegrounds || reagent_type == /singleton/reagent/nutriment/darkcoffeegrounds)
				continue
			// Leave room for coffee even if additives could fill the pitcher.
			var/amount = min(REAGENT_VOLUME(bean.reagents, reagent_type), target_volume - pitcher_reagents.total_volume - 1)
			var/list/reagent_data = LAZYACCESS(bean.reagents.reagent_data, reagent_type)
			pitcher_reagents.add_reagent(reagent_type, amount, reagent_data?.Copy(), safety = TRUE, temperature = STANDARD_COFFEE_TEMPERATURE)
		coffee_beans -= bean
		qdel(bean)

	var/drink_type = rich_grounds > total_grounds / 2 ? /singleton/reagent/drink/coffee/espresso : /singleton/reagent/drink/coffee
	pitcher_reagents.add_reagent(drink_type, target_volume - pitcher_reagents.total_volume, temperature = STANDARD_COFFEE_TEMPERATURE)
	update_icon()
	return TRUE

/obj/structure/machinery/coffeemaker/grinder/save_stock()
	var/list/stock = ..()
	var/list/saved_beans = list()
	for(var/obj/item/reagent_containers/food/snacks/grown/bean as anything in coffee_beans)
		var/list/volumes = list()
		for(var/reagent_type in bean.reagents.reagent_volumes)
			volumes["[reagent_type]"] = bean.reagents.reagent_volumes[reagent_type]
		var/plant_name = bean.seed.kitchen_tag == "richcoffee" ? "rich coffee" : "coffee"
		saved_beans += list(list("plant" = plant_name, "volumes" = volumes))
	stock["beans"] = saved_beans
	return stock

/obj/structure/machinery/coffeemaker/grinder/restore_stock(list/stock)
	..()
	if(!islist(stock["beans"]))
		return
	for(var/list/saved_bean in stock["beans"])
		if(length(coffee_beans) >= bean_capacity)
			break
		var/plant_name = saved_bean["plant"]
		var/list/volumes = saved_bean["volumes"]
		if(!(plant_name in list("coffee", "rich coffee")) || !islist(volumes))
			continue
		var/obj/item/reagent_containers/food/snacks/grown/bean = new(src, plant_name)
		bean.on_dry()
		bean.reagents.clear_reagents()
		for(var/reagent_name in volumes)
			var/reagent_type = text2path(reagent_name)
			var/amount = volumes[reagent_name]
			if(ispath(reagent_type, /singleton/reagent) && !is_abstract(reagent_type) && isnum(amount) && amount > 0)
				bean.reagents.add_reagent(reagent_type, amount, safety = TRUE)
		if(has_coffee_grounds(bean))
			coffee_beans += bean
		else
			qdel(bean)

/obj/structure/machinery/coffeemaker/grinder/test
	name = "pre-filled Impressa coffeemaker"
	initial_pitcher = /obj/item/reagent_containers/glass/beaker/pitcher
	persistent_stock = FALSE

/obj/structure/machinery/coffeemaker/grinder/test/Initialize(mapload)
	. = ..()
	var/grounds_per_scoop = /obj/item/reagent_containers/food/drinks/takeaway_cup::serving_volume / coffee_yield_per_ground
	for(var/scoop in 1 to bean_capacity)
		var/regular_coffee = scoop <= bean_capacity / 2
		var/plant_name = regular_coffee ? "coffee" : "rich coffee"
		var/grounds_type = regular_coffee ? /singleton/reagent/nutriment/coffeegrounds : /singleton/reagent/nutriment/darkcoffeegrounds
		var/obj/item/reagent_containers/food/snacks/grown/bean = new(src, plant_name)
		bean.on_dry()
		bean.reagents.add_reagent(grounds_type, grounds_per_scoop - REAGENT_VOLUME(bean.reagents, grounds_type))
		coffee_beans += bean
	update_icon()

//Coffee Cartridges: like toner, but for your coffee!
ABSTRACT_TYPE(/obj/item/coffee_cartridge)
	name = "coffeemaker cartridge"
	desc = DESC_PARENT
	icon = 'icons/obj/item/cartridges.dmi'
	icon_state = "cartridge_basic"
	///Amount of charges present/remaining on the cartridge
	var/charges = 4
	///List of drink types to produce in a single charge.
	var/list/drink_type = list(/singleton/reagent/drink/coffee = 120)

/obj/item/coffee_cartridge/get_examine_text(mob/user, distance, is_adjacent, infix, suffix, get_extended)
	. = ..()
	if(!is_adjacent)
		return
	if(charges)
		. += SPAN_NOTICE("The cartridge has [charges] portions of grounds remaining.")
	else
		. += SPAN_WARNING("The cartridge has no unspent grounds remaining.")

/obj/item/coffee_cartridge/proc/save_coffee_cartridge()
	return list("type" = "[type]", "charges" = charges)

/proc/restore_coffee_cartridge(list/data, atom/location)
	if(!islist(data) || !istext(data["type"]) || !isnum(data["charges"]))
		return
	var/cartridge_type = text2path(data["type"])
	if(!ispath(cartridge_type, /obj/item/coffee_cartridge) || is_abstract(cartridge_type))
		return
	var/obj/item/coffee_cartridge/restored_cartridge = new cartridge_type(location)
	restored_cartridge.charges = max(0, round(data["charges"]))
	return restored_cartridge

/obj/item/coffee_cartridge/generic
	name = "coffeemaker cartridge - Caffè Generico"
	desc = "A coffee cartridge manufactured by Piccionaia Coffee, for use with the Modello 3 system."

/obj/item/coffee_cartridge/fancy
	name = "coffeemaker cartridge - Caffè Fantasioso"
	desc = "A fancy coffee cartridge manufactured by Piccionaia Coffee, for use with the Modello 3 system."
	icon_state = "cartridge_blend"

//Here's the joke before I get 50 issue reports: they're all the same, and that's intentional
/obj/item/coffee_cartridge/fancy/Initialize(mapload)
	. = ..()
	var/coffee_type = pick("blend", "blue_mountain", "kilimanjaro", "mocha")
	switch(coffee_type)
		if("blend")
			name = "coffeemaker cartridge - Miscela di Piccione"
			icon_state = "cartridge_blend"
		if("blue_mountain")
			name = "coffeemaker cartridge - Montagna Blu"
			icon_state = "cartridge_blue_mtn"
		if("kilimanjaro")
			name = "coffeemaker cartridge - Kilimangiaro"
			icon_state = "cartridge_kilimanjaro"
		if("mocha")
			name = "coffeemaker cartridge - Moka Arabica"
			icon_state = "cartridge_mocha"

//We lack a decaffeinated coffee reagent, for now this is roleplay-only
/obj/item/coffee_cartridge/decaf
	name = "coffeemaker cartridge - Caffè Decaffeinato"
	desc = "A decaf coffee cartridge manufactured by Piccionaia Coffee, for use with the Modello 3 system."
	icon_state = "cartridge_decaf"

/obj/item/coffee_cartridge/hot_coco
	name = "coffeemaker cartridge - Hot Chocolate"
	desc = "A hot chocolate cartridge manufactured by Piccionaia Coffee, for use with the Modello 3 system."
	drink_type = list(/singleton/reagent/drink/hot_coco = 120)

//A pirated version of the Piccionaia Modello 3 coffeemaker. Meant for anti-corporate usage.
/obj/structure/machinery/coffeemaker/cartridge/pirate
	name = "pirated Modello 3 coffeemaker"
	desc = "A pirated Modello 3 Coffeemaker that brews coffee and holds it at the perfect temperature of 90° Celcius. Appears to be a knock-off of Getmore's Piccionaia brand."
	initial_cartridge = /obj/item/coffee_cartridge/generic
	initial_pitcher = /obj/item/reagent_containers/glass/beaker/pitcher
	coffee_cups = 15
	sugar_packs = 10
	sweetener_packs = 10
	creamer_packs = 10
	// It's a knock-off, so it won't be as good at brewing
	brew_time = 25 SECONDS

/obj/item/storage/box/coffee_cart_rack
	name = "coffeemaker cartridge rack"
	desc = "An open rack with four slots for coffeemaker cartridges."
	icon = 'icons/obj/storage/coffee_cart_rack.dmi'
	icon_state = "coffee_cartrack0"
	color = null
	label = null
	illustration = null
	storage_slots = 4
	max_storage_space = 16
	can_hold = list(/obj/item/coffee_cartridge)
	foldable = null
	chewable = FALSE
	/// Set for station-mapped racks whose contents are saved independently of the rack itself.
	var/tmp/persistent_stock_id
	var/tmp/list/persistent_stock_content

/obj/item/storage/box/coffee_cart_rack/Initialize(mapload)
	. = ..()
	if(!mapload && !persistent_stock_id)
		SSpersistence.objectsRegisterTrack(src)
	if(islist(persistent_stock_content))
		restore_stock(persistent_stock_content)
		persistent_stock_content = null

/obj/item/storage/box/coffee_cart_rack/update_icon()
	. = ..()
	var/cartridge_count = 0
	for(var/obj/item/coffee_cartridge/cartridge in contents)
		cartridge_count++
	icon_state = "coffee_cartrack[clamp(cartridge_count, 0, 4)]"

/obj/item/storage/box/coffee_cart_rack/get_persistence_hint()
	if(persistent_stock_id)
		return persistence_hint("Cartridges and their remaining charges carry over between rounds in this rack aboard the SCCV Horizon.", /singleton/persistent_type/generic/horizon_coffee_stock::stock_expiration_days, refreshes_each_round = TRUE)
	return ..()

/obj/item/storage/box/coffee_cart_rack/persistent_objects_get_content()
	return save_stock()

/obj/item/storage/box/coffee_cart_rack/persistent_objects_apply_content(content, x, y, z)
	var/turf/saved_location = locate(x, y, z)
	if(saved_location)
		forceMove(saved_location)
	if(flags_1 & INITIALIZED_1)
		restore_stock(content)
	else
		persistent_stock_content = content

/obj/item/storage/box/coffee_cart_rack/proc/save_stock()
	var/list/cartridges = list()
	for(var/obj/item/coffee_cartridge/stored_cartridge in contents)
		cartridges += list(stored_cartridge.save_coffee_cartridge())
	return list("cartridges" = cartridges)

/obj/item/storage/box/coffee_cart_rack/proc/restore_stock(list/stock)
	if(!islist(stock) || !islist(stock["cartridges"]))
		return
	for(var/list/cartridge_data in stock["cartridges"])
		if(length(contents) >= storage_slots)
			break
		var/obj/item/coffee_cartridge/restored_cartridge = restore_coffee_cartridge(cartridge_data, src)
		restored_cartridge?.on_enter_storage(src)
	update_icon()

#undef STANDARD_COFFEE_TEMPERATURE
