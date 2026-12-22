/singleton/persistent_type/generic/horizon_coffee_stock
	title = "Horizon coffee station stock"
	description = "Supplies, pitchers, cartridges, and dried coffee beans left in mapped coffee fixtures."
	requires_attribute = TRUE
	/// Retention for stock tied to a mapped coffee fixture.
	var/const/stock_expiration_days = 7
	/// The original fixtures. Moving one during a round does not change its persistence key.
	var/list/fixtures = list()
	var/stock_initialized = FALSE

/singleton/persistent_type/generic/horizon_coffee_stock/initialization_hook()
	fixtures = list()
	stock_initialized = FALSE
	if(!SSpersistence.map_supports_persistence)
		return

	for(var/obj/structure/machinery/coffeemaker/machine in world)
		CHECK_TICK
		if(!machine.persistent_stock)
			continue
		machine.persistent_stock_id = register_fixture(machine)

	for(var/obj/item/storage/box/coffee_cart_rack/rack in world)
		CHECK_TICK
		if(rack.persistent_objects_track_active || !isturf(rack.loc))
			continue
		rack.persistent_stock_id = register_fixture(rack)

	for(var/id in SSpersistence.genericGetAllAttributesForType(type))
		CHECK_TICK
		var/obj/fixture = fixtures[id]
		if(!fixture)
			continue
		var/datum/persistent_generic/saved_stock = SSpersistence.genericLoad(type, id, skip_caching = TRUE)
		if(!islist(saved_stock?.content))
			fixtures -= id
			continue
		if(istype(fixture, /obj/structure/machinery/coffeemaker))
			var/obj/structure/machinery/coffeemaker/machine = fixture
			machine.persistent_stock_content = saved_stock.content
		else
			var/obj/item/storage/box/coffee_cart_rack/rack = fixture
			rack.persistent_stock_content = saved_stock.content
	stock_initialized = TRUE

/singleton/persistent_type/generic/horizon_coffee_stock/proc/register_fixture(obj/fixture)
	var/turf/origin = get_turf(fixture)
	if(!origin || !is_station_level(origin.z))
		return
	var/id = "[fixture.type]-[origin.x]-[origin.y]-[origin.z]"
	if(fixtures[id])
		log_subsystem_persistence_error("Duplicate persistent coffee fixture '[id]' at [origin].")
		return
	fixtures[id] = fixture
	return id

/singleton/persistent_type/generic/horizon_coffee_stock/finalization_hook()
	if(!stock_initialized)
		return
	for(var/id in fixtures)
		CHECK_TICK
		var/obj/fixture = fixtures[id]
		// Replaced map fixtures must not restore stock from before their destruction.
		var/list/stock = list("cartridge" = null, "cartridges" = list())
		if(!QDELETED(fixture))
			if(istype(fixture, /obj/structure/machinery/coffeemaker))
				var/obj/structure/machinery/coffeemaker/machine = fixture
				stock = machine.save_stock()
			else
				var/obj/item/storage/box/coffee_cart_rack/rack = fixture
				stock = rack.save_stock()
		SSpersistence.genericSave(type, stock, id, expires_in_days = stock_expiration_days)
