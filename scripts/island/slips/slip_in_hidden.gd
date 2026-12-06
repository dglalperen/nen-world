class_name SlipInHidden
extends InHiddenPiece
## A slip hidden with In (the "hidden" source): the island's master veiled
## it, so plain sight passes over the spot. GyoVision reaches it like every
## other In-hidden thing (group "in_hidden"): as the viewer's Gyo reaches it
## the paper condenses out of nothing, its ink last, while a few aura wisps
## peel off the veil. Without Gyo the node is hidden outright.
##
## The SlipSource reads `reveal` to decide whether the player can see it well
## enough to take it (and to note its hint in the island guide).

var fuda: SlipFuda


func _build() -> void:
	reveal_smoothing = 0.18
	if fuda:
		add_child(fuda)
		_track_node(fuda)
	if SlipFx.detail() >= GraphicsQuality.MEDIUM:
		_wisp_emitter(self, Vector3(0, 0.1, 0), Vector3(0.12, 0.2, 0.12), 6, 0.18)


## Swaps in a new slip (a refill) under the same veil.
func set_fuda(new_fuda: SlipFuda) -> void:
	if fuda and is_instance_valid(fuda):
		_aura_nodes.erase(fuda)
		if fuda.get_parent() == self:
			fuda.queue_free()
	fuda = new_fuda
	if fuda:
		add_child(fuda)
		_track_node(fuda)
		_apply(reveal)


func _on_reveal(t: float) -> void:
	if fuda and is_instance_valid(fuda) and fuda.get_parent() == self:
		# Condensing: faint and smoky first, the paper firm only near full sight.
		fuda.presence = smoothstep(0.05, 0.85, t)
