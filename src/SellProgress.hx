package mods.inventory_merchant;

import brain.uI.UIButton;
import facade.DBFacade;
import openfl.display.Sprite;
import openfl.geom.Rectangle;

/**
 * The progress popup while selling, the same as Chest Hunter's while it opens chests: the game's plain popup
 * titled "Inventory Merchant - Sell weapons", "SELLING 12 / 24..." and a red STOP button.
 */
class SellProgress {
	var facade:DBFacade;
	var popup:NativePopup;
	var box:Sprite;
	var stopButton:UIButton;
	var done = 0;
	var total = 0;
	var onStop:Void->Void;

	public function new(facade:DBFacade, total:Int, onStop:Void->Void) {
		this.facade = facade;
		this.total = total;
		this.onStop = onStop;
		popup = NativePopup.plain(facade, "", function(p:NativePopup) {
			p.setTitle("Inventory Merchant - ", "Sell", Look.RED, " weapons");
			draw();
		});
	}

	/** Called every frame: fills the popup once the game has loaded its art. */
	public function frame():Void {
		if (popup != null)
			popup.frame();
	}

	public function update(done:Int, total:Int):Void {
		this.done = done;
		this.total = total;
		draw();
	}

	/** The progress line in the middle of the message area, STOP centered under it. */
	function draw():Void {
		if (popup == null || !popup.isReady())
			return;
		if (box != null && box.parent != null)
			box.parent.removeChild(box);
		var text = stopButton != null && onStop == null ? "STOPPING " + done + " / " + total + "..." : "SELLING " + done + " / " + total + "...";
		var line = [new Segment(text, popup.messageColor(), popup.messageFilters())];
		var size = popup.messageSize() * 1.2;
		var buttonHeight = 46.;
		var area = popup.fit(size * 3 + buttonHeight + 14, true);
		box = Look.richText(popup.art, line, new Rectangle(area.x, area.y, area.width, size * 3), size);
		if (stopButton == null) {
			var width = 170.;
			stopButton = Look.button(facade, popup.art, "STOP", new Rectangle(area.x + (area.width - width) / 2, area.y + size * 3 + 6, width, buttonHeight),
				function() {
					var stop = onStop;
					onStop = null;
					if (stop != null)
						stop();
					draw();
				}, null, null, Look.RED_BUTTON);
		}
	}

	public function close():Void {
		if (stopButton != null)
			stopButton.destroy();
		stopButton = null;
		if (popup != null)
			popup.close();
		popup = null;
		box = null;
	}
}
