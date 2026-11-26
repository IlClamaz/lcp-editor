@tool
class_name DualAnimationSync
extends Node

## DualAnimationSync
## Script @tool per selezionare, riprodurre e sincronizzare due AnimationPlayer direttamente dall'editor di Godot.

enum PlayMode {
	NONE,
	PLAYER_1_ONLY,
	PLAYER_2_ONLY,
	BOTH
}

# ---------------------------------------------------------
# ANIMATION PLAYERS
# ---------------------------------------------------------
@export_group("Animation Players")
@export var player_1: AnimationPlayer:
	set(value):
		if player_1 != value:
			player_1 = value
			if player_1 and not player_1.has_animation(animation_1):
				animation_1 = "[Nessuna]"
			_update_durations()
			notify_property_list_changed()

@export var player_2: AnimationPlayer:
	set(value):
		if player_2 != value:
			player_2 = value
			if player_2 and not player_2.has_animation(animation_2):
				animation_2 = "[Nessuna]"
			_update_durations()
			notify_property_list_changed()

# ---------------------------------------------------------
# SELEZIONE ANIMAZIONI (Popolate dinamicamente via _validate_property)
# ---------------------------------------------------------
@export_group("Animazioni Selezionate")
@export var animation_1: String = "[Nessuna]":
	set(value):
		animation_1 = value
		_on_animation_changed()

@export var animation_2: String = "[Nessuna]":
	set(value):
		animation_2 = value
		_on_animation_changed()

# ---------------------------------------------------------
# CONTROLLI DI RIPRODUZIONE (Pulsanti Inspector per Godot 4.3+)
# ---------------------------------------------------------
@export_group("Controlli Playback")
@export_tool_button("▶ Play Sincronizzato (Entrambi)", "Play") var _btn_play_both: Callable = play_both
@export_tool_button("▶ Play Player 1", "Play") var _btn_play_1: Callable = play_player_1
@export_tool_button("▶ Play Player 2", "Play") var _btn_play_2: Callable = play_player_2
@export_tool_button("⏸ Pausa / Riprendi", "Pause") var _btn_pause: Callable = toggle_pause
@export_tool_button("⏹ Stop & Reset", "Stop") var _btn_stop: Callable = stop_playback
@export_tool_button("🔄 Aggiorna Liste Animazioni", "Reload") var _btn_refresh: Callable = refresh_animations

# ---------------------------------------------------------
# TIMELINE / SCRUBBING
# ---------------------------------------------------------
@export_group("Timeline Scrubbing")
## Trascina questo cursore per visualizzare l'anteprima fotogramma per fotogramma di entrambe le animazioni sincronizzate.
@export_range(0.0, 10.0, 0.01, "suffix:s") var timeline_scrub: float = 0.0:
	set(value):
		timeline_scrub = value
		if not _is_playing or _is_paused:
			_current_time = value
			_apply_time_to_players()

# ---------------------------------------------------------
# OPZIONI DI SINCRONIZZAZIONE
# ---------------------------------------------------------
@export_group("Opzioni Sincronizzazione")
## Velocità di riproduzione (utile anche per slow-motion).
@export_range(0.1, 4.0, 0.05, "suffix:x") var speed_scale: float = 1.0

## Se attivo, ripete l'animazione in loop continuo.
@export var loop: bool = false

## Ritardo o anticipo del Player 2 in secondi:
## Valore positivo (+) = Player 2 parte in ritardo rispetto a Player 1.
## Valore negativo (-) = Player 2 parte in anticipo.
@export_range(-5.0, 5.0, 0.05, "suffix:s") var player_2_offset: float = 0.0:
	set(value):
		player_2_offset = value
		_update_durations()
		notify_property_list_changed()

## Esegui automaticamente la sincronizzazione all'avvio del gioco (in runtime).
@export var autoplay_in_game: bool = false

# ---------------------------------------------------------
# INFO E STATO
# ---------------------------------------------------------
@export_group("Info")
@export var info_status: String = "Pronto":
	set(_v):
		pass # Read-only dall'Inspector


# ---------------------------------------------------------
# STATO INTERNO
# ---------------------------------------------------------
var _play_mode: PlayMode = PlayMode.NONE
var _is_playing: bool = false
var _is_paused: bool = false
var _current_time: float = 0.0


func _ready() -> void:
	_update_durations()
	if not Engine.is_editor_hint():
		if autoplay_in_game:
			play_both()


func _process(delta: float) -> void:
	if not _is_playing or _is_paused:
		return

	var step: float = delta * speed_scale
	_current_time += step

	var max_duration := _get_max_duration()

	if max_duration > 0.0 and _current_time >= max_duration:
		if loop:
			_current_time = fmod(_current_time, max_duration) if max_duration > 0.0 else 0.0
		else:
			stop_playback()
			return

	_apply_time_to_players()
	timeline_scrub = _current_time


func _notification(what: int) -> void:
	# Prima di salvare la scena nell'editor, fermiamo il playback per evitare di salvare pose temporanee
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		if _is_playing:
			stop_playback()


func _exit_tree() -> void:
	if Engine.is_editor_hint():
		stop_playback()


# ---------------------------------------------------------
# METODI DI RIPRODUZIONE
# ---------------------------------------------------------

## Avvia entrambe le animazioni in sincronia
func play_both() -> void:
	var v1 := _is_valid_anim(player_1, animation_1)
	var v2 := _is_valid_anim(player_2, animation_2)

	if not v1 and not v2:
		push_warning("DualAnimationSync: Nessuna animazione valida selezionata su Player 1 o Player 2.")
		return

	_play_mode = PlayMode.BOTH
	_current_time = 0.0
	_is_playing = true
	_is_paused = false
	info_status = "In riproduzione (Sincronizzato)"

	_prepare_player_for_playback(player_1, animation_1)
	_prepare_player_for_playback(player_2, animation_2)
	_apply_time_to_players()


## Avvia solo l'animazione del Player 1
func play_player_1() -> void:
	if not _is_valid_anim(player_1, animation_1):
		push_warning("DualAnimationSync: Animazione non valida su Player 1.")
		return

	_play_mode = PlayMode.PLAYER_1_ONLY
	_current_time = 0.0
	_is_playing = true
	_is_paused = false
	info_status = "In riproduzione (Player 1)"

	_prepare_player_for_playback(player_1, animation_1)
	_apply_time_to_players()


## Avvia solo l'animazione del Player 2
func play_player_2() -> void:
	if not _is_valid_anim(player_2, animation_2):
		push_warning("DualAnimationSync: Animazione non valida su Player 2.")
		return

	_play_mode = PlayMode.PLAYER_2_ONLY
	_current_time = 0.0
	_is_playing = true
	_is_paused = false
	info_status = "In riproduzione (Player 2)"

	_prepare_player_for_playback(player_2, animation_2)
	_apply_time_to_players()


## Mette in pausa o riprende la riproduzione corrente
func toggle_pause() -> void:
	if not _is_playing:
		return
	_is_paused = not _is_paused
	info_status = "In pausa" if _is_paused else "In riproduzione"


## Ferma la riproduzione e riporta entrambe le animazioni all'inizio
func stop_playback() -> void:
	_is_playing = false
	_is_paused = false
	_play_mode = PlayMode.NONE
	_current_time = 0.0
	timeline_scrub = 0.0
	info_status = "Fermo (Reset)"

	_reset_player(player_1, animation_1)
	_reset_player(player_2, animation_2)


## Forza l'aggiornamento della lista delle animazioni nell'Inspector
func refresh_animations() -> void:
	_update_durations()
	notify_property_list_changed()


# ---------------------------------------------------------
# GESTIONE INTERNA DEL TIMING E DELLE POSE
# ---------------------------------------------------------

func _prepare_player_for_playback(player: AnimationPlayer, anim_name: String) -> void:
	if not _is_valid_anim(player, anim_name):
		return
	player.play(anim_name)
	player.pause()


func _reset_player(player: AnimationPlayer, anim_name: String) -> void:
	if not is_instance_valid(player):
		return
	if _is_valid_anim(player, anim_name):
		player.play(anim_name)
		player.seek(0.0, true)
	player.stop()


func _apply_time_to_players() -> void:
	if _play_mode == PlayMode.BOTH or _play_mode == PlayMode.PLAYER_1_ONLY:
		_update_player_pose(player_1, animation_1, _current_time)

	if _play_mode == PlayMode.BOTH or _play_mode == PlayMode.PLAYER_2_ONLY:
		var t2: float = _current_time - player_2_offset
		_update_player_pose(player_2, animation_2, t2)


func _update_player_pose(player: AnimationPlayer, anim_name: String, time: float) -> void:
	if not _is_valid_anim(player, anim_name):
		return

	var anim: Animation = player.get_animation(anim_name)
	if not anim:
		return

	var anim_length: float = anim.length
	if anim_length <= 0.0:
		return

	# Assicura che l'animazione corretta sia caricata
	if player.current_animation != anim_name:
		player.play(anim_name)
		player.pause()

	var target_time: float = time

	# Gestione inizio / ritardo
	if target_time < 0.0:
		target_time = 0.0
	elif target_time > anim_length:
		# Se l'animazione o la sincronizzazione è in loop
		if loop or anim.loop_mode != Animation.LOOP_NONE:
			target_time = fmod(target_time, anim_length)
		else:
			target_time = anim_length

	# Applica immediatamente la posa / i track al viewport dell'editor
	player.seek(target_time, true)


func _on_animation_changed() -> void:
	_update_durations()
	if not _is_playing:
		_current_time = 0.0
		timeline_scrub = 0.0
		_apply_time_to_players()
	notify_property_list_changed()


func _update_durations() -> void:
	var d1: float = _get_anim_duration(player_1, animation_1)
	var d2: float = _get_anim_duration(player_2, animation_2)
	var max_d: float = _get_max_duration()

	var s1 := "%.2fs" % d1 if d1 > 0.0 else "-"
	var s2 := "%.2fs" % d2 if d2 > 0.0 else "-"
	var s_max := "%.2fs" % max_d if max_d > 0.0 else "-"

	info_status = "Durata P1: %s | Durata P2: %s | Max: %s" % [s1, s2, s_max]


func _get_anim_duration(player: AnimationPlayer, anim_name: String) -> float:
	if _is_valid_anim(player, anim_name):
		var anim: Animation = player.get_animation(anim_name)
		if anim:
			return anim.length
	return 0.0


func _get_max_duration() -> float:
	var d1 := _get_anim_duration(player_1, animation_1)
	var d2 := _get_anim_duration(player_2, animation_2)
	if d2 > 0.0:
		d2 += maxf(0.0, player_2_offset)
	return maxf(d1, d2)


func _is_valid_anim(player: AnimationPlayer, anim_name: String) -> bool:
	if not is_instance_valid(player):
		return false
	if anim_name == "" or anim_name == "[Nessuna]":
		return false
	return player.has_animation(anim_name)


func _get_animation_names(player: AnimationPlayer) -> PackedStringArray:
	var list: PackedStringArray = PackedStringArray(["[Nessuna]"])
	if is_instance_valid(player):
		for a_name in player.get_animation_list():
			list.append(a_name)
	return list


# ---------------------------------------------------------
# VALIDAZIONE PROPRIETÀ PER L'INSPECTOR (Godot 4)
# ---------------------------------------------------------
func _validate_property(property: Dictionary) -> void:
	if property.name == "animation_1":
		var anims := _get_animation_names(player_1)
		property.hint = PROPERTY_HINT_ENUM
		property.hint_string = ",".join(anims)
	elif property.name == "animation_2":
		var anims := _get_animation_names(player_2)
		property.hint = PROPERTY_HINT_ENUM
		property.hint_string = ",".join(anims)
	elif property.name == "timeline_scrub":
		var max_dur := _get_max_duration()
		property.hint = PROPERTY_HINT_RANGE
		property.hint_string = "0.0,%f,0.01,suffix:s" % maxf(max_dur, 0.1)
