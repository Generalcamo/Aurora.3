/datum/unit_test/looping_sound_boundary_clips
	name = "SOUND: Loop boundary clips and reserved channels"
	groups = list("generic")

/datum/unit_test/looping_sound_boundary_clips/start_test()
	for(var/reserved_channel in GLOB.used_sound_channels)
		if(CHANNEL_HIGHEST_AVAILABLE >= reserved_channel)
			CRASH("CHANNEL_HIGHEST_AVAILABLE ([CHANNEL_HIGHEST_AVAILABLE]) overlaps reserved sound channel [reserved_channel].")

	. = UNIT_TEST_PASSED
	for(var/datum/looping_sound/sound_type as anything in typesof(/datum/looping_sound))
		if(islist(sound_type::start_sound))
			. = TEST_FAIL("[sound_type] defines start_sound as a list.")
		if(islist(sound_type::end_sound))
			. = TEST_FAIL("[sound_type] defines end_sound as a list.")

/datum/unit_test/sound_token_seek_offset
	name = "SOUND: Looping token seek offsets wrap in seconds"
	groups = list("generic")

/datum/unit_test/sound_token_seek_offset/start_test()
	var/turf/source = locate(1, 1, 1)
	var/datum/sound_token/token = new(source, 'sound/items/geiger.ogg', 0, 0, sound_duration = 2 SECONDS, repeat_sound = TRUE)
	token.Pause()
	token.start_time = token.paused_at - 3.2 SECONDS
	var/offset = token.calculate_offset()
	qdel(token)
	TEST_ASSERT_EQUAL(offset, 1.2, "Expected a 3.2-second seek into a 2-second loop to wrap to 1.2 seconds.")
	return UNIT_TEST_PASSED

/datum/unit_test/sound_channel_reservations
	name = "SOUND: Numeric channel reservations can be freed out of order"
	groups = list("generic")

/datum/unit_test/sound_channel_reservations/start_test()
	var/first_channel = SSsounds.reserve_sound_channel(src)
	var/second_channel = SSsounds.reserve_sound_channel(src)
	SSsounds.free_sound_channel(first_channel)
	var/first_channel_freed = !(first_channel in SSsounds.reserved_channels)
	var/second_channel_owned = SSsounds.using_channels[second_channel] == src
	SSsounds.free_datum_channels(src)

	TEST_ASSERT(first_channel_freed, "The first reserved channel was not freed.")
	TEST_ASSERT(second_channel_owned, "Freeing the first channel changed ownership of the second.")
	TEST_ASSERT(!(second_channel in SSsounds.reserved_channels), "Freeing the owner's channels left the second channel reserved.")
	return UNIT_TEST_PASSED
