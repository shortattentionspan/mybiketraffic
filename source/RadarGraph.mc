// Modified by Mark, 2026: new file adding the optional radar graph mode.
// Part of a derivative of kartoone/mybiketraffic, licensed under the Apache License 2.0 (see LICENSE).

using Toybox.Graphics;
using Toybox.System;
using Toybox.Lang;
using Toybox.AntPlus;

// Rolling distance-vs-time plot of the bike radar targets.
// One column is recorded per compute() call (about once a second). The newest
// column is at the right edge and older ones scroll off to the left. Distance
// runs down the screen with 0 (the bike) at the top, so an approaching car
// draws a line that climbs towards the top right as it closes in.
class RadarGraph {

	const TARGETS = 8;     // the ANT+ radar profile reports up to 8 targets
	const COL_W = 2;       // pixels per sample column
	const NO_RADAR = 255;  // marker stored in a column's first slot when the radar is not connected
	const MAX_R = 254;     // ranges are stored as whole metres in one byte

	// a target in the previous column counts as the same vehicle if it was at most
	// this far behind (closing at up to ~140 km/h relative) or slightly ahead
	const MATCH_BEHIND = 40;
	const MATCH_AHEAD = 6;

	hidden var mCols;      // number of columns kept (enough for the full screen width)
	hidden var mRanges as Lang.ByteArray;    // ByteArray [mCols * TARGETS], 0 = empty slot
	hidden var mThreats as Lang.ByteArray;   // ByteArray [mCols * TARGETS], ANT+ threat level of each slot
	hidden var mHead = 0;  // index of the next column to write
	hidden var mFilled = 0;
	hidden var mRangeM;    // full-scale distance in metres

	function initialize(rangeM) {
		mRangeM = rangeM;
		var w = System.getDeviceSettings().screenWidth;
		mCols = w / COL_W + 2;
		mRanges = new [mCols * TARGETS]b;
		mThreats = new [mCols * TARGETS]b;
	}

	// radarInfo is the array returned by AntPlus.BikeRadar.getRadarInfo(), or null if no radar
	function addSample(radarInfo as Lang.Array<AntPlus.RadarTarget>?) {
		var base = mHead * TARGETS;
		if (radarInfo == null) {
			for (var i = 0; i < TARGETS; i++) {
				mRanges[base + i] = 0;
				mThreats[base + i] = 0;
			}
			mRanges[base] = NO_RADAR;
		} else {
			var n = radarInfo.size();
			for (var i = 0; i < TARGETS; i++) {
				var r = 0;
				var t = 0;
				if (i < n && radarInfo[i] != null && radarInfo[i].threat != 0 && radarInfo[i].range != null) {
					r = radarInfo[i].range.toNumber();
					t = radarInfo[i].threat as Lang.Number;
					if (r < 1) { r = 1; }
					if (r > MAX_R) { r = MAX_R; }
				}
				mRanges[base + i] = r;
				mThreats[base + i] = t;
			}
		}
		advance();
	}

	// same as addSample but from plain arrays of ranges (metres) and threat levels, used by the simulator demo
	function addRanges(ranges as Lang.Array<Lang.Number>, threats as Lang.Array<Lang.Number>) {
		var base = mHead * TARGETS;
		for (var i = 0; i < TARGETS; i++) {
			var r = 0;
			var t = 0;
			if (i < ranges.size() && ranges[i] != null && ranges[i] > 0) {
				r = ranges[i].toNumber();
				t = threats[i];
				if (r < 1) { r = 1; }
				if (r > MAX_R) { r = MAX_R; }
			}
			mRanges[base + i] = r;
			mThreats[base + i] = t;
		}
		advance();
	}

	hidden function advance() {
		mHead = (mHead + 1) % mCols;
		if (mFilled < mCols) {
			mFilled++;
		}
	}

	function reset() {
		mHead = 0;
		mFilled = 0;
	}

	// true when the newest sample says the radar is disconnected (or nothing recorded yet)
	function noRadar() {
		if (mFilled == 0) {
			return true;
		}
		var idx = (mHead - 1 + mCols) % mCols;
		return mRanges[idx * TARGETS] == NO_RADAR;
	}

	// Draw the plot inside the rectangle x, y, w, h.
	function draw(dc, x, y, w, h, fgColor, gridColor, metric) {
		dc.setPenWidth(1);

		// frame on the top and sides only (open at the far-distance end)
		dc.setColor(gridColor, Graphics.COLOR_TRANSPARENT);
		dc.drawLine(x, y, x + w, y);
		dc.drawLine(x, y, x, y + h);
		dc.drawLine(x + w - 1, y, x + w - 1, y + h);

		// distance grid lines, labelled on the left (the oldest part of the plot)
		var step = metric ? 50.0 : 60.96; // 50 m or 200 ft
		var tickFont = Graphics.FONT_XTINY;
		var fh = dc.getFontHeight(tickFont);
		var d = step;
		while (d < mRangeM - step * 0.25) {
			var gy = y + (d * h / mRangeM).toNumber();
			for (var gx = x + 2; gx < x + w - 1; gx += 4) {
				dc.drawPoint(gx, gy);
			}
			// only label the lines when there is room for the text between them (small fields get bare grid lines)
			if (step * h / mRangeM >= fh + 2) {
				var lbl = metric ? (d + 0.5).toNumber() + "m" : (d * 3.28084 + 0.5).toNumber() + "ft";
				dc.drawText(x + 3, gy - fh, tickFont, lbl, Graphics.TEXT_JUSTIFY_LEFT);
			}
			d += step;
		}

		// vehicles, newest column at the right edge
		dc.setPenWidth(2);
		var xNow = x + w - 1; // newest column sits on the right border line, so the current-position dots are centred on it
		var xpos = xNow;
		var k = 0;
		while (k < mFilled && xpos > x) {
			var idx = (mHead - 1 - k + mCols * 2) % mCols;
			var base = idx * TARGETS;
			if (mRanges[base] != NO_RADAR) {
				var hasPrev = (k + 1 < mFilled) && (xpos - COL_W > x);
				var pbase = ((idx - 1 + mCols) % mCols) * TARGETS;
				if (hasPrev && mRanges[pbase] == NO_RADAR) {
					hasPrev = false;
				}
				for (var i = 0; i < TARGETS; i++) {
					var r = mRanges[base + i];
					if (r == 0) {
						continue;
					}
					if (r > mRangeM) {
						continue;
					}
					var t = mThreats[base + i];
					dc.setColor(t >= 2 ? Graphics.COLOR_RED : (t == 1 ? Graphics.COLOR_ORANGE : fgColor), Graphics.COLOR_TRANSPARENT);
					var py = y + 1 + (r * (h - 2) / mRangeM);

					// look for the same vehicle one second earlier
					var best = -1;
					if (hasPrev) {
						var bestDiff = 1000;
						for (var j = 0; j < TARGETS; j++) {
							var rp = mRanges[pbase + j];
							if (rp == 0) {
								continue;
							}
							var diff = rp - r;
							if (diff <= MATCH_BEHIND && diff >= -MATCH_AHEAD) {
								if (diff < 0) {
									diff = -diff;
								}
								if (diff < bestDiff) {
									bestDiff = diff;
									best = rp;
								}
							}
						}
					}
					if (best > 0) {
						// a car that just came into the plotted range is joined to the bottom edge
						if (best > mRangeM) {
							best = mRangeM;
						}
						var ppy = y + 1 + (best * (h - 2) / mRangeM);
						dc.drawLine(xpos - COL_W, ppy, xpos, py);
					} else if (k > 0) {
						dc.fillRectangle(xpos - 1, py - 1, 2, 2);
					}
					if (k == 0) {
						// current position of each vehicle: a 7 px dot with a 1 px black outline, drawn over its line
						dc.fillCircle(xpos, py, 3);
						dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
						dc.setPenWidth(1);
						dc.drawCircle(xpos, py, 3);
						dc.setPenWidth(2);
					}
				}
			}
			xpos -= COL_W;
			k++;
		}
		dc.setPenWidth(1);

		// the cyclist at time 0, distance 0: a blue arrow pointing up (direction of travel) with a 1 px black
		// outline, on the top right corner of the frame
		var cx = x + w - 1;
		var arrow = [[cx, y - 4], [cx + 4, y + 5], [cx, y + 2], [cx - 4, y + 5]]; // fits the 4 px top gutter
		dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_TRANSPARENT);
		dc.fillPolygon(arrow);
		dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
		for (var a = 0; a < arrow.size(); a++) {
			var b = arrow[(a + 1) % arrow.size()];
			dc.drawLine(arrow[a][0], arrow[a][1], b[0], b[1]);
		}
	}
}
