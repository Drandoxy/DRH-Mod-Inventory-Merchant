package mods.inventory_merchant;

import brain.assetRepository.AssetLoadingComponent;
import brain.assetRepository.ByteArrayAsset;
import brain.assetRepository.JsonAsset;
import brain.assetRepository.SwfAsset;
import facade.DBFacade;
import haxe.io.Bytes;
import openfl.display.BitmapData;
import openfl.display.MovieClip;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.geom.Matrix;

/**
 * Loads the game's coin bag (the doober_currency_coinBag symbol) from the game's own files. The bag exists only in
 * the doobers' Animate atlas, a DXT5 texture for the GPU layer that inventory UI cannot show, so the bag's part of
 * the texture is decoded into a bitmap, a few rows per frame. If that fails, the game's coin icon is used.
 */
class BagArt {
	static inline var FOLDER = "Resources/Art2D/Doobers/db_items_doobers/";
	static inline var SYMBOL = "doober_currency_coinBag";

	/** Rows of 4x4 pixel blocks decoded per frame. */
	static inline var ROWS_PER_FRAME = 4;

	/** The finished picture, kept for the session (the inventory opens often). */
	static var picture:BitmapData = null;

	var loader:AssetLoadingComponent;
	var ready:BitmapData->Void;
	var disposed = false;
	var decoding = false;
	var bytes:Bytes;
	var start = 0;
	var atlasWidth = 0;
	var left = 0;
	var top = 0;
	var width = 0;
	var height = 0;
	var row = 0;
	/** Ticks every frame while decoding. The game's mod compiler cannot link Lib.current, so it is not the stage. */
	var ticker = new Sprite();
	// One kept reference: a method read twice may be two different listeners.
	var tick:Event->Void;
	var target:BitmapData;

	public function new(facade:DBFacade, ready:BitmapData->Void) {
		this.ready = ready;
		if (picture != null) {
			ready(picture);
			return;
		}
		loader = new AssetLoadingComponent(facade);
		loader.getJsonAsset(path(FOLDER + "Animation.json"), function(asset:JsonAsset) {
			guard(function() {
				var animation:Dynamic = asset.json;
				loadRegion(spriteName(animation));
			});
		}, function() useCoin("the atlas is missing"), false);
	}

	static function path(file:String):String {
		return DBFacade.buildFullDownloadPath(file);
	}

	function guard(step:Void->Void):Void {
		if (disposed)
			return;
		try {
			step();
		} catch (error:Dynamic) {
			useCoin(error);
		}
	}

	/** The atlas sprite the bag symbol shows. */
	static function spriteName(animation:Dynamic):String {
		var symbols:Array<Dynamic> = animation.SD.S;
		for (symbol in symbols) {
			var name:String = symbol.SN;
			if (!StringTools.endsWith(name, SYMBOL))
				continue;
			var layers:Array<Dynamic> = symbol.TL.L;
			var frames:Array<Dynamic> = layers[0].FR;
			var elements:Array<Dynamic> = frames[0].E;
			return elements[0].ASI.N;
		}
		throw "no " + SYMBOL + " in the atlas";
	}

	function loadRegion(name:String):Void {
		loader.getJsonAsset(path(FOLDER + "spritemap1.json"), function(asset:JsonAsset) {
			guard(function() {
				var map:Dynamic = asset.json;
				var sprites:Array<Dynamic> = map.ATLAS.SPRITES;
				for (entry in sprites) {
					var sprite:Dynamic = entry.SPRITE;
					if (sprite.name != name)
						continue;
					if (sprite.rotated == true)
						throw "the bag is rotated in the atlas";
					left = Std.int(sprite.x);
					top = Std.int(sprite.y);
					width = Std.int(sprite.w);
					height = Std.int(sprite.h);
					loadTexture();
					return;
				}
				throw "no sprite " + name + " in the atlas";
			});
		}, function() useCoin("the atlas map is missing"), false);
	}

	function loadTexture():Void {
		loader.getByteArrayAsset(path(FOLDER + "spritemap1.atf"), function(asset:ByteArrayAsset) {
			guard(function() {
				var raw:Dynamic = asset.byteArray;
				begin(cast raw);
			});
		}, function() useCoin("the atlas texture is missing"), false);
	}

	/** Checks the ATF header: format 5 (DXT5 with alpha), then the length of the full-size image and its blocks. */
	function begin(data:Bytes):Void {
		if (data.get(0) != 0x41 || data.get(1) != 0x54 || data.get(2) != 0x46 || data.get(6) != 0xFF || data.get(12) != 5)
			throw "the atlas texture has another format";
		atlasWidth = 1 << data.get(13);
		var atlasHeight = 1 << data.get(14);
		var size = (data.get(16) << 24) | (data.get(17) << 16) | (data.get(18) << 8) | data.get(19);
		if (size != atlasWidth * atlasHeight || left + width > atlasWidth || top + height > atlasHeight)
			throw "the atlas texture has another size";
		bytes = data;
		start = 20;
		row = top >> 2;
		target = new BitmapData(width, height, true, 0);
		decoding = true;
		tick = decodeSome;
		ticker.addEventListener(Event.ENTER_FRAME, tick);
	}

	function decodeSome(_:Event):Void {
		if (!decoding)
			return;
		guard(function() {
			var last = (top + height - 1) >> 2;
			var count = 0;
			target.lock();
			while (row <= last && count < ROWS_PER_FRAME) {
				for (column in (left >> 2)...(((left + width - 1) >> 2) + 1))
					decodeBlock(column, row);
				row++;
				count++;
			}
			target.unlock();
			if (row > last)
				finish();
		});
	}

	/** One 4x4 DXT5 block: 8 alpha levels with 3-bit indices, then 4 colours with 2-bit indices. */
	function decodeBlock(column:Int, blockRow:Int):Void {
		var at = start + (blockRow * (atlasWidth >> 2) + column) * 16;
		var alphas = alphaLevels(bytes.get(at), bytes.get(at + 1));
		var colors = colorLevels(bytes.get(at + 8) | (bytes.get(at + 9) << 8), bytes.get(at + 10) | (bytes.get(at + 11) << 8));
		// The 48 alpha index bits as two halves of 24: 8 pixels each.
		var low = bytes.get(at + 2) | (bytes.get(at + 3) << 8) | (bytes.get(at + 4) << 16);
		var high = bytes.get(at + 5) | (bytes.get(at + 6) << 8) | (bytes.get(at + 7) << 16);
		for (i in 0...16) {
			var x = column * 4 + (i & 3) - left;
			var y = blockRow * 4 + (i >> 2) - top;
			if (x < 0 || y < 0 || x >= width || y >= height)
				continue;
			var bits = i < 8 ? low >> (i * 3) : high >> ((i - 8) * 3);
			// The soft drop shadow stays below half opacity: drop it, keep the bag.
			var alpha = (alphas[bits & 7] - 128) * 2;
			if (alpha <= 0)
				continue;
			if (alpha > 255)
				alpha = 255;
			var color = colors[(bytes.get(at + 12 + (i >> 2)) >> ((i & 3) * 2)) & 3];
			target.setPixel32(x, y, (alpha << 24) | color);
		}
	}

	static function alphaLevels(a:Int, b:Int):Array<Int> {
		var levels = [a, b];
		if (a > b) {
			for (i in 1...7)
				levels.push(Std.int(((7 - i) * a + i * b) / 7));
		} else {
			for (i in 1...5)
				levels.push(Std.int(((5 - i) * a + i * b) / 5));
			levels.push(0);
			levels.push(255);
		}
		return levels;
	}

	static function colorLevels(a:Int, b:Int):Array<Int> {
		return [mix(a, b, 3), mix(a, b, 0), mix(a, b, 2), mix(a, b, 1)];
	}

	/** Two 5-6-5 colours mixed, `share` thirds of the first, as 0xRRGGBB. */
	static function mix(a:Int, b:Int, share:Int):Int {
		var rest = 3 - share;
		var red = Std.int((((a >> 11) & 31) * share + ((b >> 11) & 31) * rest) * 255 / 93);
		var green = Std.int((((a >> 5) & 63) * share + ((b >> 5) & 63) * rest) * 255 / 189);
		var blue = Std.int(((a & 31) * share + (b & 31) * rest) * 255 / 93);
		return (red << 16) | (green << 8) | blue;
	}

	/** Crops the bag and halves it (the atlas is twice the game's size), so it stays sharp at the button's size. */
	function finish():Void {
		stopDecoding();
		var full = target;
		target = null;
		var bounds = full.getColorBoundsRect(0xFF000000, 0, false);
		if (bounds.isEmpty()) {
			full.dispose();
			throw "the bag is empty";
		}
		var small = new BitmapData(Math.ceil(bounds.width / 2), Math.ceil(bounds.height / 2), true, 0);
		small.draw(full, new Matrix(0.5, 0, 0, 0.5, -bounds.x / 2, -bounds.y / 2), null, null, null, true);
		full.dispose();
		picture = small;
		ready(small);
	}

	function stopDecoding():Void {
		if (decoding)
			ticker.removeEventListener(Event.ENTER_FRAME, tick);
		decoding = false;
		bytes = null;
	}

	function useCoin(reason:Dynamic):Void {
		if (disposed)
			return;
		stopDecoding();
		ErrorLog.report("Could not load the coin bag, showing the coin", reason);
		loader.getSwfAsset(path("Resources/Art2D/UI/db_UI_HUD.swf"), function(asset:SwfAsset) {
			if (disposed)
				return;
			try {
				var coin:MovieClip = cast asset.instantiateRuntimeSymbol("coin_icon", []);
				coin.stop();
				var bounds = coin.getBounds(coin);
				var scale = 70 / Math.max(bounds.width, bounds.height);
				var art = new BitmapData(Math.ceil(bounds.width * scale), Math.ceil(bounds.height * scale), true, 0);
				art.draw(coin, new Matrix(scale, 0, 0, scale, -bounds.x * scale, -bounds.y * scale), null, null, null, true);
				ready(art);
			} catch (error:Dynamic) {
				ErrorLog.report("Could not load the coin icon", error);
			}
		});
	}

	public function dispose():Void {
		if (disposed)
			return;
		disposed = true;
		stopDecoding();
		if (target != null)
			target.dispose();
		target = null;
		if (loader != null)
			loader.destroy();
		loader = null;
	}
}
