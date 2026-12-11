package mods.inventory_merchant;

import brain.uI.UIButton;
import facade.DBFacade;
import openfl.display.Bitmap;
import openfl.display.BitmapData;
import openfl.display.DisplayObject;
import openfl.display.DisplayObjectContainer;
import openfl.display.MovieClip;
import openfl.display.PixelSnapping;
import openfl.display.Sprite;
import openfl.events.MouseEvent;
import openfl.filters.GlowFilter;
import openfl.geom.Rectangle;

/**
 * The square money bag button in the corner of the Loot panel, in the inventory slot style (dark rim, bevel,
 * warm brown inside), with the game's coin bag artwork (BagArt).
 */
class BagButton {
	public var button(default, null):UIButton;
	public var root(default, null):MovieClip;

	var size:Float;
	var bagArt:BagArt;

	public function new(facade:DBFacade, parent:DisplayObjectContainer, rect:Rectangle, callback:Void->Void) {
		size = rect.width;
		root = new MovieClip();
		root.name = "inventoryMerchantBag";
		root.x = rect.x;
		root.y = rect.y;
		parent.addChild(root);
		var face = new Sprite();
		face.mouseEnabled = false;
		root.addChild(face);
		var art = new Sprite();
		art.mouseEnabled = false;
		art.mouseChildren = false;
		root.addChild(art);
		function paint(over:Bool):Void {
			var g = face.graphics;
			g.clear();
			var r = size * 0.36;
			// Inventory slot look: dark outline, a darker bevel ring, then the slot's warm brown with light from the top.
			g.lineStyle(2, 0x2E1300);
			g.beginFill(over ? 0x8A4C0C : 0x6E3602);
			g.drawRoundRect(0, 0, size, size, r, r);
			g.endFill();
			g.lineStyle();
			var bevel = new openfl.geom.Matrix();
			bevel.createGradientBox(size * 0.9, size * 0.9, Math.PI / 2, size * 0.05, size * 0.05);
			g.beginGradientFill(openfl.display.GradientType.LINEAR, [0x4E2100, 0x7A3E06], [1, 1], [0, 255], bevel);
			g.drawRoundRect(size * 0.05, size * 0.05, size * 0.9, size * 0.9, r * 0.85, r * 0.85);
			g.endFill();
			var m = new openfl.geom.Matrix();
			m.createGradientBox(size * 0.8, size * 0.8, Math.PI / 2, size * 0.1, size * 0.1);
			g.beginGradientFill(openfl.display.GradientType.RADIAL, over ? [0xB27A44, 0x8A4E1A] : [0x9A643A, 0x7A4416], [1, 1], [0, 255], m);
			g.drawRoundRect(size * 0.1, size * 0.1, size * 0.8, size * 0.8, r * 0.7, r * 0.7);
			g.endFill();
			// A golden glow around the box, stronger on hover.
			root.filters = [over ? new GlowFilter(0xFFD534, 1, 14, 14, 2.4, 1) : new GlowFilter(0xFFC21A, 0.75, 10, 10, 1.6, 1)];
		}
		paint(false);
		// Hit area over the whole square.
		var hit = new MovieClip();
		hit.graphics.beginFill(0xFFFFFF, 0.01);
		hit.graphics.drawRect(0, 0, size, size);
		hit.graphics.endFill();
		root.addChild(hit);
		button = new UIButton(facade, root);
		button.rolloverFilter = null;
		button.releaseCallback = callback;
		button.navigationSelectedInteraction = function() paint(true);
		button.navigationSetToUnselectedInteraction = function() paint(false);
		root.addEventListener(MouseEvent.MOUSE_OVER, function(_) {
			paint(true);
			facade.menuNavigationController.setFocusedUiObject(button);
		});
		root.addEventListener(MouseEvent.MOUSE_OUT, function(_) paint(false));
		// The game's coin bag, with a soft golden glow; it appears once it is loaded.
		bagArt = new BagArt(facade, function(picture:BitmapData) {
			var bag = new Bitmap(picture, PixelSnapping.AUTO, true);
			var scale = size * 0.64 / Math.max(picture.width, picture.height);
			bag.scaleX = bag.scaleY = scale;
			bag.x = (size - picture.width * scale) / 2;
			bag.y = (size - picture.height * scale) / 2;
			art.addChild(bag);
			art.filters = [new GlowFilter(0xFFD534, 0.7, 8, 8, 2, 1)];
		});
	}

	public var visible(get, set):Bool;

	function get_visible():Bool
		return root.visible;

	function set_visible(value:Bool):Bool
		return root.visible = value;

	public function dispose():Void {
		bagArt.dispose();
		if (root.parent != null)
			root.parent.removeChild(root);
		button.destroy();
	}
}
