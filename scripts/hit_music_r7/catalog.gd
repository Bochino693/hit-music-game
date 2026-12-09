extends RefCounted

const CATALOG_PATH: String = "res://data/hit_music_songs.json"
const RHYTHM: Script = preload("res://scripts/hit_music_r7/rhythm_profile.gd")
const USER_CATALOG: Script = preload("res://scripts/hit_music_r7/user_catalog.gd")

static func all_songs() -> Array:
	var file := FileAccess.open(CATALOG_PATH, FileAccess.READ)
	if file == null:
		push_error("Hit Music catalog not found: " + CATALOG_PATH)
		return []

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_error("Hit Music catalog root must be a Dictionary.")
		return []

	var raw_songs: Variant = (parsed as Dictionary).get("songs", [])
	if not raw_songs is Array:
		push_error("Hit Music catalog field 'songs' must be an Array.")
		return []

	var result: Array = []
	for raw_song in raw_songs:
		if not raw_song is Dictionary:
			continue
		var song: Dictionary = (raw_song as Dictionary).duplicate(true)
		if not _slot_disponivel(song):
			continue
		_prepare_colors(song)
		result.append(song)

	# Musicas cadastradas pelo operador entram no fim da lista. Do ponto
	# de vista do jogo nao ha diferenca: mesmo seletor, mesmo ranking,
	# mesma geracao de fase.
	for user_song in USER_CATALOG.all_user_songs():
		if not user_song is Dictionary:
			continue
		var extra: Dictionary = (user_song as Dictionary).duplicate(true)
		_prepare_colors(extra)
		result.append(extra)

	return result


## SLOT: musica que ja esta cadastrada no catalogo, mas cujo arquivo
## ainda nao foi colocado no projeto ("slot": true). Enquanto o audio
## nao existir ela simplesmente nao aparece; no dia em que o .mp3 for
## colocado em songs/ com o nome combinado, ela entra sozinha, ja com
## cores, universo e classificacao etaria. Capa e video sao opcionais.
static func _slot_disponivel(song: Dictionary) -> bool:
	if not bool(song.get("slot", false)):
		return true
	var audio_path: String = str(song.get("audio", ""))
	if audio_path.is_empty():
		return false
	if not (ResourceLoader.exists(audio_path) or FileAccess.file_exists(audio_path)):
		return false
	for campo in ["cover", "video"]:
		var caminho: String = str(song.get(campo, ""))
		if caminho.is_empty():
			continue
		if not (ResourceLoader.exists(caminho) or FileAccess.file_exists(caminho)):
			song[campo] = ""
	return true


static func get_song(song_id: String) -> Dictionary:
	for song in all_songs():
		if str(song.get("id", "")) == song_id:
			return song
	return {}


## Perfil da dificuldade. Nasce derivado do BPM (rhythm_profile.gd) e
## recebe por cima o que a musica tiver ajustado no JSON. Uma tela nova
## que so informe o bpm ja sai com aproximacao, janelas de acerto e
## densidade coerentes com o proprio andamento.
static func get_difficulty(song: Dictionary, difficulty_name: String) -> Dictionary:
	return RHYTHM.build(song, difficulty_name)


static func _prepare_colors(song: Dictionary) -> void:
	var colors_value: Variant = song.get("colors", {})
	if not colors_value is Dictionary:
		song["colors"] = {
			"primary": Color(0.05, 0.92, 1.0, 1.0),
			"secondary": Color.WHITE,
			"accent": Color(1.0, 0.84, 0.05, 1.0),
			"dark": Color(0.01, 0.02, 0.05, 1.0),
		}
		return

	var raw_colors: Dictionary = colors_value as Dictionary
	var prepared: Dictionary = {}
	prepared["primary"] = _color_from_value(raw_colors.get("primary", "#10E6F2"))
	prepared["secondary"] = _color_from_value(raw_colors.get("secondary", "#FFFFFF"))
	prepared["accent"] = _color_from_value(raw_colors.get("accent", "#FFE11A"))
	prepared["dark"] = _color_from_value(raw_colors.get("dark", "#020611"))
	song["colors"] = prepared


static func _color_from_value(value: Variant) -> Color:
	if value is Color:
		return value
	return Color.from_string(str(value), Color.WHITE)
