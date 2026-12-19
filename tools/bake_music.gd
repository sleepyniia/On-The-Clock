extends SceneTree
## One-off tool: renders the two built-in songs to WAV files so the game (especially the web build,
## where threads are unavailable) can just load them. Re-run after changing scripts/music.gd:
##   Godot_console.exe --headless --path . --script tools/bake_music.gd
## Replace either file with your own song any time (assets/music/intro.ogg etc. win over these).

const MusicGen := preload("res://scripts/music.gd")


func _init() -> void:
	var dir := ProjectSettings.globalize_path("res://assets/music")
	DirAccess.make_dir_recursive_absolute(dir)
	var intro := MusicGen.make_loop()
	var play := MusicGen.make_play_loop()
	print("intro  -> ", intro.save_to_wav(dir + "/intro.wav"), "  ", snappedf(intro.get_length(), 0.1), "s")
	print("gameplay -> ", play.save_to_wav(dir + "/gameplay.wav"), "  ", snappedf(play.get_length(), 0.1), "s")
	quit()
