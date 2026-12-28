class_name FriendBody
extends Node3D
## Another player, as the animals see them. Blows are passed on to that player's own game.

var pid: String = ""
var aboard: bool = false
var down: bool = false

func hurt(amount: float, by: Creature) -> void:
	NetworkManager.tell({"e": "hurt", "to": pid, "a": snappedf(amount, 0.1), "by": by.info["name"]})
