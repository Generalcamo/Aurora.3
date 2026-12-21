#define SOUND_STOPPED FLAG(15)

// Sound tokens, a datumized handler for spatial sound.
// Uses the spatial grid to track clients in range and add them as listeners
// Updated by the SSsound_tokens subsystem every tick when requested by client so that if the source or listener moves, the sound updates accordingly.
/datum/sound_token
	/// The atom playing the sound.
	var/atom/source
	/// The master copy of the playing sound.
	var/sound/sound
	/// Sound maximum range
	var/range
	/// Sound falloff
	var/falloff_exponent
	/// Sound falloff distance
	var/falloff_distance
	/// k:v list of listener mobs and the clients that have received playback.
	var/alist/listeners = alist()
	/// Last muted playback status sent to each listener.
	var/alist/muted_listeners = alist()
	///k:v list of mobs : bool. Used to quickly check whether a mob is allowed to hear this noise. This is null by default which means ANY MOB can hear this.
	var/alist/allowed_listeners
	/// The required sound-effect toggle, or null for playback without a toggle.
	var/sound_type
	/// The client preference volume channel to apply to the sound.
	var/volume_channel
	/// Whether BYOND handles attenuation for the configured sound datum.
	var/use_engine_falloff
	/// Whether the sound uses its configured environment instead of the listener's area.
	var/fixed_environment
	/// The fallback or fixed environment originally configured on the sound.
	var/engine_environment
	/// Are the sounds affected by pressure?
	var/pressure_affected
	/// Are the sounds subject to reverb?
	var/use_reverb
	/// Are we ignoring walls?
	var/ignore_walls
	/// Status of the playing sound
	var/status = NONE
	/// world.time when the sound started (or when the sound file was last changed). Used to calculate playback offset for new listeners.
	var/start_time
	/// Real time in deciseconds when the sound was paused.
	var/paused_at
	/// Duration of the current sound file in deciseconds. Used to wrap offset for looping sounds.
	var/sound_duration
	/// Timer that deletes a one-shot token.
	var/end_timer
	/// Whether to refresh the audience as the source or nearby clients move.
	var/track_source = TRUE
	///Tracks our source and anything holding it, so the sound follows whoever carries it around.
	var/datum/movement_detector/move_tracker
	/// Spatial grid cells intersecting the sound's range.
	var/list/datum/spatial_grid_cell/tracked_cells = list()
	/// The source turf used to calculate tracked cells.
	var/turf/tracked_turf
	/// Wall-aware listeners cached for the current tick.
	var/list/visible_listeners
	/// Last tick on which the wall-aware audience was calculated.
	var/visibility_update_time = -1

/datum/sound_token/New(atom/source, soundin, range, volume, falloff_exponent = SOUND_FALLOFF_EXPONENT, falloff_distance = SOUND_DEFAULT_FALLOFF_DISTANCE, sound_duration, list/allowed_listeners, pressure_affected = TRUE, use_reverb = TRUE, ignore_walls = TRUE, volume_channel, repeat_sound = FALSE, delete_on_end = FALSE, sound_type, engine_falloff, fixed_environment = FALSE)
	..()
	src.source = source
	src.range = range
	src.falloff_exponent = falloff_exponent
	src.falloff_distance = falloff_distance
	src.sound_duration = sound_duration
	src.pressure_affected = pressure_affected
	src.use_reverb = use_reverb
	src.ignore_walls = ignore_walls
	src.volume_channel = volume_channel
	src.sound_type = sound_type
	src.fixed_environment = fixed_environment
	if(!isnull(allowed_listeners))
		src.allowed_listeners = alist()
		for(var/mob/listener as anything in allowed_listeners)
			src.allowed_listeners[listener] = TRUE

	if(istype(soundin, /sound))
		sound = soundin
		use_engine_falloff = TRUE
	else
		sound = sound(get_sfx(soundin), repeat = repeat_sound, volume = volume)
		if(!isnull(engine_falloff))
			use_engine_falloff = TRUE
			sound.falloff = engine_falloff
			sound.environment = 0
			sound.echo = null
	engine_environment = sound.environment
	sound.channel = 0
	start_time = REALTIMEOFDAY
	if(!track_source)
		sound.channel = SSsounds.reserve_sound_channel(src)

	RegisterSignal(source, COMSIG_QDELETING, TYPE_PROC_REF(/datum, qdel_self))
	if(track_source)
		if(ismovable(source))
			move_tracker = new(source, CALLBACK(src, PROC_REF(source_moved)))
		source_moved()
	else
		var/turf/source_turf = get_turf(source)
		if(source_turf)
			for(var/mob/listener in SSspatial_grid.orthogonal_range_search(source_turf, SPATIAL_GRID_CONTENTS_TYPE_CLIENTS, range))
				var/turf/listener_turf = get_turf(listener)
				if(listener_turf && listener_turf.z == source_turf.z && get_dist_euclidian(source_turf, listener_turf) <= range && add_listener(listener))
					update_listener(listener)
	if(delete_on_end && !sound.repeat)
		end_timer = addtimer(CALLBACK(src, PROC_REF(on_sound_ended)), sound_duration, TIMER_STOPPABLE | TIMER_DELETE_ME)

/datum/sound_token/Destroy()
	Stop()
	sound = null
	allowed_listeners = null
	visible_listeners = null
	return ..()

/datum/sound_token/proc/Stop()
	if(status & SOUND_STOPPED)
		return
	status |= SOUND_STOPPED

	if(end_timer)
		deltimer(end_timer)
		end_timer = null
	QDEL_NULL(move_tracker)
	for(var/datum/spatial_grid_cell/cell as anything in tracked_cells)
		UnregisterSignal(cell, list(SPATIAL_GRID_CELL_ENTERED(SPATIAL_GRID_CONTENTS_TYPE_CLIENTS), SPATIAL_GRID_CELL_EXITED(SPATIAL_GRID_CONTENTS_TYPE_CLIENTS)))
	tracked_cells.Cut()
	tracked_turf = null

	for(var/mob/listener as anything in listeners)
		remove_listener(listener)
	if(sound.channel)
		SSsounds.free_sound_channel(sound.channel)
		sound.channel = 0
	UnregisterSignal(source, COMSIG_QDELETING)
	source = null

/datum/sound_token/proc/release_idle_channel()
	if(!track_source || !sound.channel || (status & SOUND_STOPPED))
		return
	for(var/listener, playing_client in listeners)
		if(playing_client)
			return
	SSsounds.free_sound_channel(sound.channel)
	sound.channel = 0

/datum/sound_token/proc/SetVolume(new_volume)
	if(status & SOUND_STOPPED)
		return
	new_volume = clamp(new_volume, 0, 100)
	if(sound.volume == new_volume)
		return
	sound.volume = new_volume
	update_all_listeners()

/datum/sound_token/proc/Pause()
	if(status & (SOUND_STOPPED | SOUND_PAUSED))
		return
	paused_at = REALTIMEOFDAY
	status |= SOUND_PAUSED
	update_all_listeners()

/// Normally called Resume but I don't want to give people false hope about being unable to un-stop a sound
/datum/sound_token/proc/Unpause()
	if(!(status & SOUND_PAUSED) || (status & SOUND_STOPPED))
		return
	start_time += REALTIMEOFDAY - paused_at
	paused_at = null
	status &= ~SOUND_PAUSED
	update_all_listeners()

///Lets us update the sound to a new one.
/datum/sound_token/proc/update_sound(soundin, volume, sound_duration, repeat_sound)
	var/sound/null_sound = sound(channel = sound.channel)
	for(var/mob/listener, playing_client in listeners)
		if(playing_client)
			SEND_SOUND(playing_client, null_sound)
		listeners[listener] = null
	muted_listeners = alist()
	sound = sound(get_sfx(soundin), repeat = repeat_sound, volume = volume, channel = sound.channel)
	src.sound_duration = sound_duration
	start_time = REALTIMEOFDAY
	if(status & SOUND_PAUSED)
		paused_at = start_time
	for(var/mob/listener as anything in listeners)
		update_listener(listener)
	release_idle_channel()

/datum/sound_token/proc/update_all_listeners()
	for(var/mob/listener as anything in listeners)
		if(listener.client)
			SSsound_tokens.clients_needing_update[listener.client] = TRUE
		else
			remove_listener(listener)

/// If the sound source moves, update tracked cells then refresh all listener positions.
/datum/sound_token/proc/source_moved()
	var/turf/source_turf = get_turf(source)
	if(source_turf == tracked_turf)
		return
	visibility_update_time = -1
	update_tracked_cells(source_turf)
	update_all_listeners()

///Update tracked cells; happens on movement. We need to check if anyone is now out of cell range and kick them out.
/datum/sound_token/proc/update_tracked_cells(turf/source_turf)
	var/list/new_cells = source_turf ? SSspatial_grid.get_cells_in_range(source_turf, range) : list()
	var/list/removed_cells = tracked_cells - new_cells
	for(var/datum/spatial_grid_cell/cell as anything in removed_cells)
		UnregisterSignal(cell, list(SPATIAL_GRID_CELL_ENTERED(SPATIAL_GRID_CONTENTS_TYPE_CLIENTS), SPATIAL_GRID_CELL_EXITED(SPATIAL_GRID_CONTENTS_TYPE_CLIENTS)))

	// Remove listeners whose mob is no longer in any remaining member cell
	if(length(removed_cells))
		for(var/mob/listener as anything in listeners)
			if(!(SSspatial_grid.get_cell_of(listener) in new_cells))
				remove_listener(listener)

	for(var/datum/spatial_grid_cell/cell as anything in new_cells - tracked_cells)
		RegisterSignal(cell, SPATIAL_GRID_CELL_ENTERED(SPATIAL_GRID_CONTENTS_TYPE_CLIENTS), PROC_REF(on_cell_client_entered))
		RegisterSignal(cell, SPATIAL_GRID_CELL_EXITED(SPATIAL_GRID_CONTENTS_TYPE_CLIENTS), PROC_REF(on_cell_client_exited))
		for(var/mob/listener in cell.client_contents)
			add_listener(listener)
	tracked_cells = new_cells
	tracked_turf = source_turf

/// Signal handler for SPATIAL_GRID_CELL_ENTERED on tracked cells. Adds newly arriving mobs as listeners.
/datum/sound_token/proc/on_cell_client_entered(datum/source, list/entering_mobs)
	SIGNAL_HANDLER
	for(var/mob/listener in entering_mobs)
		if(add_listener(listener))
			SSsound_tokens.clients_needing_update[listener.client] = TRUE

/// Signal handler for SPATIAL_GRID_CELL_EXITED on tracked cells. Removes mobs who have left all member cells.
/datum/sound_token/proc/on_cell_client_exited(datum/source, list/exiting_mobs)
	SIGNAL_HANDLER
	for(var/mob/listener in exiting_mobs)
		if(!(listener in listeners))
			continue
		if(!listener.client || !(SSspatial_grid.get_cell_of(listener) in tracked_cells))
			remove_listener(listener)
		else
			SSsound_tokens.clients_needing_update[listener.client] = TRUE

/datum/sound_token/proc/PrivCanListen(mob/listener)
	return listener.client && !isnewplayer(listener) && listener.can_hear() && (!sound_type || (listener.client.prefs?.sfx_toggles & sound_type)) && (isnull(allowed_listeners) || allowed_listeners[listener])

/// Adds a listener to the sound. returns TRUE if we already were added, or for some reason couldnt be added.
/datum/sound_token/proc/add_listener(mob/listener)
	if(!listener.client || isnewplayer(listener) || (!isnull(allowed_listeners) && !allowed_listeners[listener]))
		return FALSE
	if(listener in listeners)
		return TRUE
	listeners[listener] = null
	LAZYOR(listener.sound_tokens, src)
	if(listener != source) //this is possible...yea... :/
		RegisterSignal(listener, COMSIG_QDELETING, PROC_REF(remove_listener))
	RegisterSignal(listener, COMSIG_MOB_LOGOUT, PROC_REF(remove_listener))
	RegisterSignal(listener, COMSIG_MOB_DEAFNESS_CHANGED, PROC_REF(listener_deafness_update))
	return TRUE

/// Remove a listener from the sound.
/datum/sound_token/proc/remove_listener(mob/listener)
	SIGNAL_HANDLER
	var/client/playing_client = listeners[listener]
	if(playing_client)
		SEND_SOUND(playing_client, sound(channel = sound.channel))
	listeners -= listener
	muted_listeners -= listener
	LAZYREMOVE(listener.sound_tokens, src)
	if(listener != source)
		UnregisterSignal(listener, COMSIG_QDELETING)
	UnregisterSignal(listener, list(COMSIG_MOB_LOGOUT, COMSIG_MOB_DEAFNESS_CHANGED))
	if(playing_client)
		release_idle_channel()

/// Respond to changes in listener deafness.
/datum/sound_token/proc/listener_deafness_update(mob/source)
	SIGNAL_HANDLER
	update_listener(source)

/datum/sound_token/proc/update_listener(mob/listener)
	if(QDELETED(src) || (status & SOUND_STOPPED) || !(listener in listeners))
		return
	if(!listener.client)
		remove_listener(listener)
		return

	var/client/playing_client = listeners[listener]
	if(playing_client && playing_client != listener.client)
		SEND_SOUND(playing_client, sound(channel = sound.channel))
		listeners[listener] = null
		muted_listeners -= listener
		playing_client = null
		release_idle_channel()

	if(track_source && !(SSspatial_grid.get_cell_of(listener) in tracked_cells))
		remove_listener(listener)
		return

	var/turf/source_turf = get_turf(source)
	var/turf/listener_turf = get_turf(listener)
	if(!source_turf || !listener_turf || source_turf.z != listener_turf.z || !PrivCanListen(listener))
		if(playing_client)
			mute_listener(listener, playing_client)
		return
	var/distance = get_dist_euclidian(source_turf, listener_turf)
	if(distance > range)
		if(playing_client)
			mute_listener(listener, playing_client)
		return
	if(!ignore_walls)
		if(visibility_update_time != world.time)
			visible_listeners = get_hearers_in_view(range, source_turf)
			visibility_update_time = world.time
		if(!(listener in visible_listeners))
			if(playing_client)
				mute_listener(listener, playing_client)
			return

	var/seek_offset = !playing_client && sound_duration ? calculate_offset() : null
	if(!isnull(seek_offset) && !sound.repeat && seek_offset >= sound_duration / (1 SECONDS))
		return
	var/reserving_channel = !sound.channel
	if(reserving_channel)
		sound.channel = SSsounds.reserve_sound_channel(src)

	sound.status = playing_client ? status | SOUND_UPDATE : status
	sound.offset = seek_offset
	if(use_engine_falloff)
		sound.wait = 0
		sound.x = source_turf.x - listener_turf.x
		sound.z = source_turf.y - listener_turf.y
		sound.y = 1
		sound.priority = clamp(255 - distance, 0, 255)
		var/area/listener_area = get_area(listener_turf)
		var/listener_environment = listener_area?.sound_environment
		sound.environment = fixed_environment || isnull(listener_environment) ? engine_environment : listener_environment
		SEND_SOUND(listener, sound)
		listeners[listener] = listener.client
		muted_listeners -= listener
		return

	var/volume = sound.volume
	var/path_multiplier = ignore_walls ? 1 : get_sound_path_volume_multiplier(listener_turf, source_turf)
	var/heard = listener.playsound_local(source_turf, vol = volume * path_multiplier, falloff_exponent = falloff_exponent, channel = sound.channel, pressure_affected = pressure_affected, sound_to_use = sound, max_distance = range, falloff_distance = falloff_distance, use_reverb = use_reverb, volume_channel = volume_channel, min_volume = 5 * path_multiplier)
	sound.volume = volume
	if(heard)
		listeners[listener] = listener.client
		muted_listeners -= listener
	else if(playing_client)
		mute_listener(listener, playing_client)
	else if(reserving_channel)
		release_idle_channel()

/datum/sound_token/proc/mute_listener(mob/listener, client/playing_client)
	var/mute_status = status | SOUND_MUTE | SOUND_UPDATE
	if(muted_listeners[listener] == mute_status)
		return
	muted_listeners[listener] = mute_status
	sound.status = mute_status
	sound.offset = null
	SEND_SOUND(playing_client, sound)

///Calculates the offset to give the sound for people who start hearing it mid-play
/datum/sound_token/proc/calculate_offset()
	var/offset = ((status & SOUND_PAUSED) ? paused_at : REALTIMEOFDAY) - start_time
	if(sound.repeat && sound_duration)
		offset -= floor(offset / sound_duration) * sound_duration
	return offset / (1 SECONDS) // sound.offset is in seconds, everything above is in deciseconds

///The sound should have ended on all clients. Time to destroy the sound token.
/datum/sound_token/proc/on_sound_ended()
	end_timer = null
	qdel(src)

#undef SOUND_STOPPED
