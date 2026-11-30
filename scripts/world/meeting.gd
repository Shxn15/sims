class_name Meeting
extends Node
## Treffen (Kontakte-App): Figuren aus dem eigenen Haushalt oder der Nachbarsfamilie begleiten die
## gesteuerte Figur. Sie laufen mit, steigen als Beifahrer ins Auto, kommen mit auf die Yacht oder
## setzen sich hinten auf den Jetski. Wechselt man die Figur (Tab), folgen sie der neuen.

signal changed

var world: Node                     ## GameWorld
var members: Array[Player] = []


func leader() -> Player:
	return world.player if world else null


func has(p: Player) -> bool:
	return members.has(p)


## Lädt eine Figur zum Treffen ein. Gibt eine Meldung für das Handy/HUD zurück.
func invite(p: Player) -> String:
	var l := leader()
	if p == null or l == null or p == l:
		return ""
	if members.has(p):
		return "%s ist schon dabei." % p.display_name()
	if p.brain == null:
		return ""
	members.append(p)
	p.brain.join_meeting(l, members.size() - 1)
	changed.emit()
	if p.brain.task == SimBrain.Task.COMING:
		return "%s ist auf dem Weg zu dir!" % p.display_name()
	return "%s kommt mit!" % p.display_name()


func dismiss(p: Player) -> void:
	if not members.has(p):
		return
	members.erase(p)
	if p.brain:
		p.brain.leave_meeting()
	_renumber()
	changed.emit()


func dismiss_all() -> void:
	for p in members.duplicate():
		dismiss(p)


## Die gesteuerte Figur hat gewechselt: sie verlässt ggf. die Gruppe, die anderen folgen ihr.
func set_leader(new_leader: Player) -> void:
	if members.has(new_leader):
		members.erase(new_leader)
	for m in members:
		if m.brain:
			m.brain.leader = new_leader
	_renumber()
	changed.emit()


func _renumber() -> void:
	for i in range(members.size()):
		if members[i].brain:
			members[i].brain.follow_slot = i


func names() -> String:
	var out: Array[String] = []
	for m in members:
		out.append(m.display_name().get_slice(" ", 0))
	return ", ".join(out)


func _process(_delta: float) -> void:
	# Mitglieder, die nicht mehr folgen (z. B. jetzt gesteuert), entfernen
	for m in members.duplicate():
		if not is_instance_valid(m) or m.controlled or m.brain == null or not m.brain.in_meeting():
			members.erase(m)
			changed.emit()
