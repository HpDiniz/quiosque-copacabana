extends GutTest

func test_visit_and_help() -> void:
	var sm = SocialManager
	var vid = await sm.start_visit("host1")
	assert_ne(vid, "")
	var r = await sm.help_friend("host1", "prep")
	assert_true(r.get("allowed", false))
	var r2 = await sm.help_friend("host1", "prep")
	# server-side cooldown: a second help in the same window is refused
	assert_false(r2.get("allowed", true))
	assert_eq(r2.get("reason"), "cooldown")

func test_remove_friend() -> void:
	SocialManager.friends = [{"id":"f1"},{"id":"f2"}]
	SocialManager.remove_friend("f1")
	assert_eq(SocialManager.friends.size(), 1)

func test_ranking() -> void:
	var top = await SocialManager.fetch_ranking(5, 0)
	assert_true(typeof(top) == TYPE_ARRAY)
	var mine = await SocialManager.fetch_my_rank()
	assert_true(mine.has("rank"))
