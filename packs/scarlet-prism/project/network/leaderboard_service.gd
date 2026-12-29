class_name LeaderboardService
# The online scoreboard, switched off: nothing is sent and nothing is asked. The menus get the answers they
# would get without a connection. The scores of this session still show in the ranking menu.
# The player's best score is not kept here but in the game's own save file (save/save_manager.gd).

const SCORE_BUCKET_SIZE: int = 10000000
const PAGE_SIZE: int = 5

var local_scores: Dictionary = {}
var bucket_cache = null

func init_service() -> void:
	pass

func send_score(data: ScoreData) -> void:
	if data.score > 0:
		local_scores[local_scores.size()] = data.get_dict()

func fetch_buckets():
	return {}

func fetch_page(page: int = 1, unique_names: bool = false) -> Array:
	return []

func has_next_page(page: int, unique_names: bool = false) -> bool:
	return false
