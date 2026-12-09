package mods.inventory_merchant;

/**
 * Sells weapons one at a time through the game's own store request (the same call as the native
 * Sell button). Each weapon is checked again right before its request: still owned, not equipped.
 */
class Seller {
	static inline var TIMEOUT = 15.0;

	var native:Native;
	var queue:Array<String>;
	var finished:(Int, Float, Int) -> Void;
	var progress:Void->Void;
	var log:String->Void;
	var waiting:String = null;
	var waitingCoins = 0.;
	var since = 0.;
	var stopped = false;

	public var total(default, null):Int;
	public var done(default, null) = 0;

	/** The weapons sold, kept for the result popup (they leave the inventory). */
	public var soldItems(default, null):Array<account.ItemInfo> = [];
	var waitingItem:account.ItemInfo;

	var sold = 0;
	var coins = 0.;
	var failed = 0;

	public function new(native:Native, ids:Array<String>, finished:(Int, Float, Int) -> Void, progress:Void->Void, log:String->Void) {
		this.native = native;
		this.queue = ids.copy();
		this.finished = finished;
		this.progress = progress;
		this.log = log;
		total = ids.length;
	}

	/** STOP: no new requests; the run ends once the one already sent answers (or after 3 s). */
	public function stop():Void {
		if (queue.length > 0)
			log("sell: stopped by hand, " + queue.length + " weapons left unsold");
		queue = [];
		stopAt = haxe.Timer.stamp();
	}

	var stopAt = 0.;

	/** Called every frame: sends the next request once the previous one has answered. */
	public function tick():Void {
		if (stopped)
			return;
		if (waiting != null) {
			if (haxe.Timer.stamp() - since > TIMEOUT || (stopAt > 0 && haxe.Timer.stamp() - stopAt > 3)) {
				log("sell: weapon " + waiting + " got no answer in " + TIMEOUT + " s, skipped");
				answer(waiting, false);
			}
			return;
		}
		if (queue.length == 0) {
			stopped = true;
			finished(sold, coins, failed);
			return;
		}
		var uid = queue.shift();
		var item = native.item(uid);
		if (item == null || item.isEquipped || item.avatarId != 0) {
			log("sell: weapon " + uid + " skipped (gone or equipped)");
			failed++;
			done++;
			progress();
			return;
		}
		waiting = uid;
		waitingCoins = item.sellCoins;
		waitingItem = item;
		since = haxe.Timer.stamp();
		try {
			account.StoreServices.sellWeapon(native.facade(), item.databaseId, function(_:Dynamic) answer(uid, true), function(error:Dynamic) {
				log("sell: weapon " + uid + " NOT sold: " + Std.string(error));
				answer(uid, false);
			});
		} catch (error:Dynamic) {
			log("sell: weapon " + uid + " could not be sent: " + Std.string(error));
			answer(uid, false);
		}
	}

	function answer(uid:String, ok:Bool):Void {
		// A late answer for a request already given up on is ignored.
		if (waiting != uid)
			return;
		waiting = null;
		done++;
		if (ok) {
			sold++;
			coins += waitingCoins;
			if (waitingItem != null)
				soldItems.push(waitingItem);
			log("sell: weapon " + uid + " sold for " + waitingCoins + " coins");
		} else
			failed++;
		progress();
	}
}
