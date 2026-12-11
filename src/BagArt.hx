package mods.inventory_merchant;

import brain.assetRepository.AssetLoadingComponent;
import brain.assetRepository.StarlingAssetMapper;
import brain.assetRepository.SwfAsset;
import facade.DBFacade;
import openfl.display.BitmapData;
import openfl.display.MovieClip;
import openfl.geom.ColorTransform;
import openfl.geom.Matrix;
import openfl.geom.Rectangle;

/**
 * Loads the game's coin bag (the doober_currency_coinBag symbol) from the game's own files: the doobers' Animate
 * atlas on DRH 20, their SWF on DRH 18 and 19. If that fails, the game's coin icon is used.
 */
class BagArt {
	static inline var FOLDER = "Resources/Art2D/Doobers/db_items_doobers";
	static inline var SYMBOL = "doober_currency_coinBag";

	/** The size the bag is drawn at, in pixels: twice the finished picture's, so that its edges end up smooth. */
	static inline var SIZE = 280;

	/** The finished picture, kept for the session (the inventory opens often). */
	static var picture:BitmapData = null;

	var facade:DBFacade;
	var loader:AssetLoadingComponent;
	var ready:BitmapData->Void;
	var disposed = false;

	public function new(facade:DBFacade, ready:BitmapData->Void) {
		this.facade = facade;
		this.ready = ready;
		if (picture != null) {
			ready(picture);
			return;
		}
		loader = new AssetLoadingComponent(facade);
		var path = DBFacade.buildFullDownloadPath(FOLDER);
		try {
			if (StarlingAssetMapper.getActorAtlasFile(path) != null)
				facade.assetLoadingComponent.queueStarlingAssetsForPath(path, function() fromAtlas(path));
			else
				fromSwf(FOLDER + ".swf", SYMBOL, SIZE, showBag, function(error:Dynamic) useCoin(error));
		} catch (error:Dynamic) {
			useCoin(error);
		}
	}

	/** Called once the game has the atlas: Starling draws the bag. */
	function fromAtlas(path:String):Void {
		if (disposed)
			return;
		try {
			var key = StarlingAssetMapper.getActorAtlasKeyFromPath(path);
			var animation = facade.assetLoadingComponent.createAnimationFromAtlas(key, SYMBOL);
			if (animation == null)
				throw "no " + SYMBOL + " in the atlas";
			// Starling draws at the game window's scale: the first picture only tells how much larger it has to be.
			var sample = animation.drawToBitmapData(null, 0, 0);
			animation.scale = SIZE / Math.max(sample.width, sample.height);
			sample.dispose();
			var art = animation.drawToBitmapData(null, 0, 0);
			animation.dispose();
			showBag(art);
		} catch (error:Dynamic) {
			useCoin(error);
		}
	}

	function fromSwf(file:String, symbol:String, size:Float, done:BitmapData->Void, failed:Dynamic->Void):Void {
		loader.getSwfAsset(DBFacade.buildFullDownloadPath(file), function(asset:SwfAsset) {
			if (disposed)
				return;
			try {
				var clip:MovieClip = cast asset.instantiateRuntimeSymbol(symbol, []);
				clip.stop();
				var bounds = clip.getBounds(clip);
				var scale = size / Math.max(bounds.width, bounds.height);
				var art = new BitmapData(Math.ceil(bounds.width * scale), Math.ceil(bounds.height * scale), true, 0);
				art.draw(clip, new Matrix(scale, 0, 0, scale, -bounds.x * scale, -bounds.y * scale), null, null, null, true);
				done(art);
			} catch (error:Dynamic) {
				failed(error);
			}
		}, function() failed(file + " could not be loaded"));
	}

	/**
	 * Drops the bag's soft drop shadow, which would look like a smudge on the dark button, then crops and halves the picture.
	 * The shadow stays below half opacity, so doubling the opacity above half keeps only the bag.
	 */
	function showBag(art:BitmapData):Void {
		art.colorTransform(art.rect, new ColorTransform(1, 1, 1, 2, 0, 0, 0, -255));
		var bounds:Rectangle = art.getColorBoundsRect(0xFF000000, 0, false);
		if (bounds.isEmpty()) {
			art.dispose();
			throw "the bag is empty";
		}
		var bag = new BitmapData(Math.ceil(bounds.width / 2), Math.ceil(bounds.height / 2), true, 0);
		bag.draw(art, new Matrix(0.5, 0, 0, 0.5, -bounds.x / 2, -bounds.y / 2), null, null, null, true);
		art.dispose();
		picture = bag;
		ready(bag);
	}

	function useCoin(reason:Dynamic):Void {
		if (disposed)
			return;
		ErrorLog.report("Could not load the coin bag, showing the coin", reason);
		fromSwf("Resources/Art2D/UI/db_UI_HUD.swf", "coin_icon", SIZE / 2, ready, function(error:Dynamic) ErrorLog.report("Could not load the coin icon", error));
	}

	public function dispose():Void {
		if (disposed)
			return;
		disposed = true;
		if (loader != null)
			loader.destroy();
		loader = null;
	}
}
