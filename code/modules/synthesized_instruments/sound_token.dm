// Instrument notes have a short, sequenced lifetime and keep their channels until they end.
/datum/sound_token/instrument
	track_source = FALSE
	var/datum/sound_player/player

/datum/sound_token/instrument/New(atom/source, sound/sound, range, fixed_environment, datum/sound_player/player)
	src.player = player
	..(source, sound, range, sound_type = ASFX_INSTRUMENT, fixed_environment = fixed_environment)
	player.subscribe(src)

/datum/sound_token/instrument/Stop()
	if(player)
		player.unsubscribe(src)
		player = null
	return ..()
