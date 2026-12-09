package mods.inventory_merchant;

import account.ItemInfo;
import facade.DBFacade;
import openfl.geom.Rectangle;

/**
 * The result after selling, in the same native popup as Chest Hunter's chest results: "Inventory Merchant - Sold", "Sold 24
 * weapons for 359,453 coins", and the tile of every sold weapon marked SOLD (100 a page, with arrows and swipes
 * for more pages, scrolling inside a page), closed with OK.
 */
class SoldPopup {
	var popup:NativePopup;
	var results:Results;
	var closed = false;

	public function new(facade:DBFacade, inventory:Dynamic, items:Array<ItemInfo>, coins:Float, failed:Int, onClose:Void->Void) {
		var got:Array<Loot> = [];
		for (item in items) {
			var loot = new Loot();
			loot.weaponId = Std.int(item.databaseId);
			loot.item = item;
			loot.sold = 1;
			got.push(loot);
		}
		popup = NativePopup.one(facade, "INVENTORY_MERCHANT_SOLD", "OK", function() {
			dispose();
			onClose();
		}, function(p:NativePopup) {
			p.setTitle("Inventory Merchant - ", "Sold", Look.GREEN, "");
			var size = p.messageSize();
			var headerHeight = size * 1.6 + (failed > 0 ? size * 1.5 : 0);
			var padding = size * 0.8;
			results = new Results(facade);
			var ready = results.prepare(inventory);
			// Wide enough for 6 tiles a row, then as tall as the rows need (up to the screen); beyond that it scrolls.
			if (ready && got.length > 0)
				p.widen(results.neededWidth(6));
			var width = p.inside().width;
			var gridHeight = ready ? results.gridHeight(got.length, width) : 0;
			var area = p.fit(headerHeight + padding + gridHeight + 2, true);
			var wide = p.inside();
			var sold = got.length;
			var header:Array<Segment> = [
				new Segment("Sold " + sold + (sold == 1 ? " weapon" : " weapons") + " for ", p.messageColor(), p.messageFilters()),
				new Segment(Rarity.grouped(coins) + " coins", Look.YELLOW, p.messageFilters())
			];
			Look.richText(p.art, header, new Rectangle(area.x, area.y, area.width, size * 1.4), size);
			var top = area.y + size * 1.6;
			if (failed > 0) {
				var why = [new Segment(failed + " could not be sold", 0xFF6A5A, p.messageFilters())];
				Look.richText(p.art, why, new Rectangle(area.x, top, area.width, size * 1.3), size * 0.85);
				top = top + size * 1.5;
			}
			top = top + padding;
			if (ready)
				results.build(p.art, new Rectangle(wide.x, top, wide.width, Math.max(Results.TILE, area.bottom - top)), got);
		});
	}

	/** Called every frame: fills the popup once the game has loaded its art. */
	public function frame():Void {
		if (popup != null)
			popup.frame();
	}

	/** False once the game no longer shows it. */
	public function isOpen():Bool {
		return !closed && popup != null && popup.open();
	}

	public function dispose():Void {
		if (closed)
			return;
		closed = true;
		if (results != null)
			results.dispose();
		results = null;
		if (popup != null)
			popup.close();
		popup = null;
	}
}
