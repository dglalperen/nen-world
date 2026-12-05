extends Node3D
## Puts the challenge board (ChallengeBoard) in the valley: south-east of
## the dojo, past the Hatsu range's south rope, on open ground outside every
## WorldLayout footprint, with its fighting marks (ChallengeBout) beside it.
## Hooked into the world the way PartnerSpawner and WandererSpawner are (a
## node in scenes/sandbox.tscn). The board shows itself only in free
## training, offline (ChallengeBoard.allowed).


func _ready() -> void:
	var board := ChallengeBoard.new()
	board.name = "Board"
	add_child(board)
