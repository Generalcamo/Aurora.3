/**
 *	Hot drinks machine
 *		Low Supply
 *		Free
 */

/obj/structure/machinery/vending/coffee
	name = "\improper Hot Drinks machine"
	desc = "A vending machine which dispenses hot drinks."
	persistent_stock = TRUE
	product_ads = "Have a drink!;Drink up!;It's good for you!;Would you like a hot joe?;I'd kill for some coffee!;The best beans in the galaxy.;Only the finest brew for you.;Mmmm. Nothing like a coffee.;I like coffee, don't you?;Coffee helps you work!;Try some tea.;We hope you like the best!;Try our new chocolate!;Admin conspiracies"
	icon_state = "coffee"
	icon_vend = "coffee-vend"
	icon_screen = "coffee-screen"
	light_mask = "coffee-lightmask"
	vend_delay = 34
	idle_power_usage = 211 //refrigerator - believe it or not, this is actually the average power consumption of a refrigerated vending machine according to NRCan.
	vend_id = "coffee"
	products = list(
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/coffee = 8,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/tea = 8,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/green_tea = 4,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/chai_tea = 4,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/hot_cider = 4,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/hot_chocolate = 4,
		/obj/item/reagent_containers/food/snacks/donut/normal = 6
	)
	contraband = list(
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/ice = 5,
		/obj/item/reagent_containers/food/drinks/carton/soymilk = 2
	)
	prices = list(
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/coffee = 2,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/tea = 2,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/green_tea = 2.25,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/chai_tea = 2.50,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/hot_cider = 2.50,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/hot_chocolate = 2,
		/obj/item/reagent_containers/food/snacks/donut/normal = 2.50
	)
	premium = list(
		/obj/item/reagent_containers/glass/beaker/teapot/ = 5
	)
	vending_sound = 'sound/machines/vending/vending_coffee.ogg'
	cooling_temperature = T0C + 57 //Optimal coffee temperature
	heating_temperature = T0C + 100 //ULTRA HOT COFFEE
	temperature_setting = -1
	light_color = COLOR_BROWN
	manufacturer = "nanotrasen"

/obj/structure/machinery/vending/coffee/vended_product_post(obj/vended, mob/user)
	. = ..()
	var/obj/item/reagent_containers/food/drinks/takeaway_cup/cup = vended
	if(!istype(cup))
		return
	if(user)
		cup.set_customer(user.name)
	cup.set_order(cup.name)

/obj/structure/machinery/vending/coffee/apply_persistent_stock()
	// Keep stock saved under the original drink paths when replacing them with takeaway cups.
	var/static/list/cup_replacements = list(
		/obj/item/reagent_containers/food/drinks/coffee = /obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/coffee,
		/obj/item/reagent_containers/food/drinks/tea = /obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/tea,
		/obj/item/reagent_containers/food/drinks/greentea = /obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/green_tea,
		/obj/item/reagent_containers/food/drinks/chaitea = /obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/chai_tea,
		/obj/item/reagent_containers/food/drinks/hotcider = /obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/hot_cider,
		/obj/item/reagent_containers/food/drinks/h_chocolate = /obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/hot_chocolate
	)
	if(islist(persistent_stock_content))
		for(var/old_path in cup_replacements)
			var/old_key = "[old_path]|[CAT_NORMAL]"
			var/new_key = "[cup_replacements[old_path]]|[CAT_NORMAL]"
			if(!(new_key in persistent_stock_content) && isnum(persistent_stock_content[old_key]))
				persistent_stock_content[new_key] = persistent_stock_content[old_key]
	return ..()

/obj/structure/machinery/vending/coffee/free
	name = "\improper Free Hot Drinks machine"
	desc = "A vending machine which dispenses complimentary hot drinks."
	random_itemcount = 0
	products = list(
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/coffee = 12,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/tea = 8,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/hot_chocolate = 8,
		/obj/item/reagent_containers/food/snacks/donut/normal = 6
	)
	prices = list()

/obj/structure/machinery/vending/coffee/low_supply
	products = list(
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/coffee = 2,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/tea = 3,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/green_tea = 1,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/chai_tea = 1,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/hot_cider = 1,
		/obj/item/reagent_containers/food/drinks/takeaway_cup/nanotrasen/open/hot_chocolate = 1,
		/obj/item/reagent_containers/food/snacks/donut/normal = 2
	)

/obj/structure/machinery/vending/coffee/all_currencies
	accepted_currencies = CURRENCY_ALL

/obj/item/vending_refill/coffee
	name = "coffee resupply canister"
	vend_id = "coffee"
	charges = 38
