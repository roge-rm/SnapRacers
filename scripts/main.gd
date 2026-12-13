extends Node

## The first scene. It just hands over to Game, which runs the screens, or
## starts the dedicated server or the gallery checker when that's what it's
## asked to be.


func _ready() -> void:
	var gallery := GalleryCheck.wanted()
	if not gallery.is_empty():
		GalleryCheck.run(self, gallery)
	elif DedicatedServer.wanted():
		Game.start_server(self)
	else:
		Game.start(self)
