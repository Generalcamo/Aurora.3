SUBSYSTEM_DEF(sound_tokens)
	name = "Sound Tokens"
	wait = 1
	flags = SS_TICKER | SS_BACKGROUND | SS_NO_INIT

	var/alist/clients_needing_update = alist()
	var/list/currentrun = list()

/datum/controller/subsystem/sound_tokens/fire(resumed)
	if(!resumed)
		for(var/client/listening_client as anything in clients_needing_update)
			currentrun += listening_client
		clients_needing_update = alist()
	while(length(currentrun))
		var/client/listening_client = currentrun[currentrun.len]
		currentrun.len--
		var/mob/listener = listening_client?.mob
		if(listener?.sound_tokens)
			for(var/datum/sound_token/token as anything in listener.sound_tokens.Copy())
				token.update_listener(listener)
		if(MC_TICK_CHECK)
			break

/datum/controller/subsystem/sound_tokens/Recover()
	clients_needing_update = SSsound_tokens.clients_needing_update
	for(var/client/listening_client as anything in SSsound_tokens.currentrun)
		clients_needing_update[listening_client] = TRUE
