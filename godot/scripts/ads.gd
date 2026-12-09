extends Node
## Ads. On a phone they come from the NeonAds Android plugin (AdMob). Anywhere
## else there are no ads: interstitials are skipped and rewards are just given.

## Real ad units only in the Google Play build (export preset "Android Store", feature
## "store"). Test APKs keep Google's test units, so tapping ads while testing is safe.
const STORE := {
	# Sunrunner's own AdMob units go here before the store release (until then: test units).
	"interstitial": "ca-app-pub-3940256099942544/1033173712",
	"rewarded": "ca-app-pub-3940256099942544/5224354917",
	"banner": "ca-app-pub-3940256099942544/6300978111",
}
const TEST := {
	"interstitial": "ca-app-pub-3940256099942544/1033173712",
	"rewarded": "ca-app-pub-3940256099942544/5224354917",
	"banner": "ca-app-pub-3940256099942544/6300978111",
}
var _units: Dictionary = STORE if OS.has_feature("store") else TEST
var INTERSTITIAL_ID: String = _units.interstitial
var REWARDED_ID: String = _units.rewarded
var BANNER_ID: String = _units.banner

var _ads: Object
var _after_interstitial := Callable()
var _on_reward := Callable()
var _after_rewarded := Callable()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Engine.has_singleton("NeonAds"):
		_ads = Engine.get_singleton("NeonAds")
		_ads.interstitial_closed.connect(_interstitial_closed)
		_ads.rewarded_closed.connect(_rewarded_closed)
		_ads.start(INTERSTITIAL_ID, REWARDED_ID)


var banner_on := false


## A small banner ad, only on menus and in the Hangar (never during a run).
func show_banner(top := false) -> void:
	if Save.no_ads:
		return
	banner_on = true
	# (no has_method check: Android plugin methods don't show up in has_method)
	if _ads:
		_ads.showBanner(BANNER_ID, top)


func hide_banner() -> void:
	banner_on = false
	if _ads:
		_ads.hideBanner()


## True where the law asks for a way to change ad consent (UK, EEA, some US states).
func privacy_options_required() -> bool:
	return _ads != null and _ads.isPrivacyOptionsRequired()


## Google Play's rating card over the game (Google decides if and how often it shows).
func request_review() -> void:
	if _ads:
		_ads.requestReview()


## Asks Android (13+) for permission to show the game's reminders.
func request_notification_permission() -> void:
	if _ads:
		_ads.requestNotificationPermission()


## One reminder a day for the next days at about [param hour]:00 (replaces older ones,
## so they stop on their own if the player stops playing).
func schedule_reminders(titles: PackedStringArray, bodies: PackedStringArray, hour := 19) -> void:
	if _ads:
		_ads.scheduleReminders(titles, bodies, hour)


## Android's share sheet with a picture (absolute path) and a line of text.
## Returns false where sharing isn't available (desktop), so the caller can say so.
func share_image(path: String, text: String) -> bool:
	if _ads:
		_ads.shareImage(path, text)
		return true
	return false


## Opens Google's consent form so the player can change their ad choices.
func show_privacy_options() -> void:
	if _ads:
		_ads.showPrivacyOptions()


## Whether a reward video can be shown right now.
func rewarded_ready() -> bool:
	return _ads == null or _ads.isRewardedReady()


## Shows a full-screen ad if one is loaded, then calls [param done] either way.
func show_interstitial(done: Callable) -> void:
	if not Save.no_ads and _ads and _ads.showInterstitial():
		_after_interstitial = done
		Audio.duck(true)
		_note("showing a full-screen ad between runs")
	else:
		done.call()


## Shows a reward video. [param reward] runs only if it was watched to the end;
## [param done] runs afterwards either way.
func show_rewarded(reward: Callable, done := Callable()) -> void:
	if _ads == null:
		reward.call()
		if done.is_valid():
			done.call()
		return
	if _ads.showRewarded():
		_on_reward = reward
		_after_rewarded = done
		Audio.duck(true)
		_note("showing a reward video")
	elif done.is_valid():
		done.call()


func _note(what: String) -> void:
	var m := get_tree().root.get_node_or_null("Main")
	if m and m.has_method("trace_note"):
		m.trace_note(what)


func _interstitial_closed() -> void:
	Audio.duck(false)
	var f := _after_interstitial
	_after_interstitial = Callable()
	if f.is_valid():
		f.call()


func _rewarded_closed(earned: bool) -> void:
	Audio.duck(false)
	if earned and _on_reward.is_valid():
		_on_reward.call()
	var f := _after_rewarded
	_on_reward = Callable()
	_after_rewarded = Callable()
	if f.is_valid():
		f.call()



## Between runs only: a full-screen ad at most once every few runs, never in the first runs.
func between_runs(done: Callable) -> void:
	Save.runs_since_ad += 1
	if Save.no_ads or Save.runs < Rules.FIRST_AD_AFTER_RUNS or Save.runs_since_ad < Rules.RUNS_PER_INTERSTITIAL:
		done.call()
		return
	Save.runs_since_ad = 0
	Save.save_game()
	show_interstitial(done)


## After the player upgraded or bought a craft, on leaving the Hangar (Shubham's ask):
## a full-screen ad, never in the first runs and only if a flight came since the last one.
func after_upgrade(done: Callable) -> void:
	if Save.no_ads or Save.runs < Rules.FIRST_AD_AFTER_RUNS or Save.runs_since_ad < 1:
		done.call()
		return
	Save.runs_since_ad = 0
	Save.save_game()
	show_interstitial(done)


## For the test build's menu: is the ads plugin there, and is a reward video loaded?
func status() -> String:
	if _ads == null:
		return "no plugin (rewards are free)"
	return "video ready" if _ads.isRewardedReady() else "loading"
