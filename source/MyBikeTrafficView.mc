// Modified by Mark, 2026: optional radar graph mode (see RadarGraph.mc).
// Original work: kartoone/mybiketraffic, licensed under the Apache License 2.0 (see LICENSE).

using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.Sensor;
using Toybox.Lang;

// so there is a little bit of trickery here ... the index in the array corresponds to the font constant 
// ... so no need to reference the array (but probably should) once you have found the index for the font that fits
var fonts as Lang.Array<Graphics.FontDefinition> = [Graphics.FONT_XTINY,Graphics.FONT_TINY,Graphics.FONT_SMALL,Graphics.FONT_MEDIUM,Graphics.FONT_LARGE,
             Graphics.FONT_NUMBER_MILD,Graphics.FONT_NUMBER_MEDIUM,Graphics.FONT_NUMBER_HOT,Graphics.FONT_NUMBER_THAI_HOT];
             
class MyBikeTrafficView extends WatchUi.DataField {

	hidden var metric = true;	
	hidden var vertical = true; // layout (stacked vertical values, or side-by-size horizontal values)
	
	// layout related vars
	// cannot use the strings file when drawing directly onto dc
	hidden var mLabels as Lang.Array = [];
	hidden var mLabelsONE = [
		WatchUi.loadResource($.Rez.Strings.ml1_vc), 
		WatchUi.loadResource($.Rez.Strings.ml1_lvc), 
		WatchUi.loadResource($.Rez.Strings.ml1_rspd), 
		WatchUi.loadResource($.Rez.Strings.ml1_aspd), 
		WatchUi.loadResource($.Rez.Strings.ml1_lspd), 
		WatchUi.loadResource($.Rez.Strings.ml1_dist) 
	];
	hidden var mLabelsTWO = [
		WatchUi.loadResource($.Rez.Strings.ml2_vc), 
		WatchUi.loadResource($.Rez.Strings.ml2_lvc), 
		WatchUi.loadResource($.Rez.Strings.ml2_rspd), 
		WatchUi.loadResource($.Rez.Strings.ml2_aspd), 
		WatchUi.loadResource($.Rez.Strings.ml2_lspd), 
		WatchUi.loadResource($.Rez.Strings.ml2_dist) 
	];
	hidden var mLabelsTHREE as Lang.Array = [
		WatchUi.loadResource($.Rez.Strings.ml3_vc), 
		WatchUi.loadResource($.Rez.Strings.ml3_lvc), 
		WatchUi.loadResource($.Rez.Strings.ml3_rspd), 
		WatchUi.loadResource($.Rez.Strings.ml3_aspd), 
		WatchUi.loadResource($.Rez.Strings.ml3_lspd), 
		WatchUi.loadResource($.Rez.Strings.ml3_dist) 
	];
	hidden var mLabelDebug;
    hidden var mLabelY = 2; 
    hidden var mLabelFont = Graphics.FONT_SMALL;
    hidden var mValueFont = Graphics.FONT_MEDIUM;
    hidden var mUnitsFont = Graphics.FONT_XTINY; // always use tiny font for kph/mph
	hidden var labelX as Lang.Array<Lang.Numeric> = [0, 0]; // array of X coordinates (only two entries for vertical layout strategy, as many entries as data values being displayed for horizontal layout) 
	hidden var labelY as Lang.Array<Lang.Numeric> = [0, 0]; // array of Y coordinates (only two entries for horizontal layout strategy, as many entries as data values being displayed for horizontal layout)
	hidden var numFields = 0; // this ends up being a count of the array below which is read from the app settings
	hidden var displayedFields as Lang.Array<Lang.Number> = [0]; // field ids in the order the user chose
	hidden var mPositions as Lang.Array<Lang.Number> = [1, 0, 0, 2, 0, 0]; // position setting of each field (0 = off)
	hidden var whichFields as Lang.Array<Lang.Number> = [1, 0, 0, 0, 0, 0]; // positional array ... position 0 - total count, position 1 - lap count, position 2 - approach speed, position 3 - absolute vehicle speed, position 4 - last vehicle speed, position 5 - closest vehicle distance... 0 means don't include, 1 means include ... if ALL FOUR are zero then just display total count 
	
	hidden var testString = "8";   // start out using small text string for font layout ... change this as the counts get larger
    hidden var totalDigits = 2; 	// this is the total digit count for both the vehicle count field and lap count field ... assume 4
    hidden var needLayout = false;  // flag to set if we need to manually re-layout b/c count has increased enough to increase number of digits
	
	// this is where all the real computational work happens - MyBikeTrafficFitConributions
	hidden var mFitContributor; 
	
	// optional graph mode (displayMode setting = 1): distance-vs-time plot of the radar targets
	hidden var mGraph = null;
	hidden var mGraphX = 0;
	hidden var mGraphY = 0;
	hidden var mGraphW = 0;
	hidden var mGraphH = 0;
	hidden var mColField = -1; // text field shown in the right-hand column of a full-width graph field (-1 = no column)
	hidden var mColX = 0;      // left edge of that column
	hidden var mColFont = Graphics.FONT_XTINY;
	hidden var mDemoT = 0; // only used by the simulator demo build

    function initialize(properties as Lang.Array) {
        DataField.initialize();

        // get device settings to determine whether metric or statue units
        var sys = System.getDeviceSettings();
        metric = sys.distanceUnits != System.UNIT_STATUTE;

        // get app settings (passed from the Application class when constructing this view) to determine which fields to display
        // properties[0..5] are display positions (0 = off, 1..6 = order), the same scheme as current upstream
        displayedFields = [];
        for (var slot = 1; slot <= whichFields.size(); slot++) {
        	for (var f = 0; f < whichFields.size(); f++) {
        		if (properties[f] == slot) {
        			displayedFields.add(f);
        		}
        	}
        }
        for (var f = 0; f < whichFields.size(); f++) {
        	mPositions[f] = properties[f] == null ? 0 : properties[f];
        	whichFields[f] = (properties[f] != null && properties[f] > 0) ? 1 : 0;
        	if (properties[f] != null && properties[f] > whichFields.size()) {
        		displayedFields.add(f);
        	}
        }

		// graph mode replaces the text fields; text stays the default
		if (properties[6] == 1 || demoBuild()) {
			var range = properties[7];
			if (range == null || range < 20 || range > 250) {
				range = 150;
			}
			mGraph = new RadarGraph(range);
		}

        // manually set how many and which fields visible to debug drawing the layout
        // whichFields = [0, 0, 1, 0, 0, 1];
        
        // for simplicity, let's count how many fields are displayed
        var i;
        for (i=0; i<whichFields.size(); i++) {	
          numFields = numFields + whichFields[i];
        }
        
        // if no fields selected, then force the total count to be displayed
        // setup the labels based on how many fields displayed
        switch (numFields) {
        	case 0:
        		whichFields[0] = 1;
        		displayedFields = [0];
        		numFields = 1;
        		// no break here so that we also setup the labels correctly by executing case 1
        	case 1:
				mLabels = mLabelsONE;
				break;        		
        	case 2:
				mLabels = mLabelsTWO;
				break;        		
        	case 3:
        	case 4:
			case 5:
			case 6:
				mLabels = mLabelsTHREE;
				break;
		}        		
        
        mFitContributor = new MyBikeTrafficFitContributions(self, metric);
    }
    
    function countDigits(num) {
      	return num<1000?num<100?num<10?1:2:num<1000?3:4:5;
    }

    function selectFont(dc as Graphics.Dc, width, height) {
        //var testString = "88.88"; //Dummy string to test data width
        var fontIdx;
        var dimensions = [0, 0];
        //Search through fonts from biggest to smallest
        for (fontIdx = (fonts.size() - 1); fontIdx > 0; fontIdx--) {
            dimensions = dc.getTextDimensions(testString, fonts[fontIdx]);
            if ((dimensions[0] <= width) && (dimensions[1] <= height)) {
                //If this font fits, it is the biggest one that does
                break;
            }
        } 
        return fontIdx;
    }

    // Two layout strategies
    // 	1. displaying three fields, need to stack
    // 	2. displaying one or two fields, can go side-by-side, or (three fields if wide-layout)
    function onLayout(dc) {
//    	System.println("onLayout");
        var width = dc.getWidth();
        var height = dc.getHeight();
        if (mGraph != null) {
        	layoutGraph(dc, width, height);
        }
        var top = 5;
//        mLabelDebug = width + " " + height + " " + top;
        
        // lots of horizontal room for number of fields we are displaying ... more room if we do horizontal layout
		if (numFields==1 || ((numFields < 3 || width > 180) && height<150)) {
			vertical = false;
			var vroom = height - top;
			var labelDim = dc.getTextDimensions(testString, mLabelFont);
			var vfontmax = vroom - labelDim[1];
			var hfontmax = Math.round(width/numFields);
			mValueFont = selectFont(dc, hfontmax, vfontmax);
			labelY = [ top, labelDim[1] ];
			// silly, but easiest way to do this is to simply handle all scenarios (1 field, 2 field, 3 fields, etc...) manually
			switch (numFields) {
				case 1: labelX = [ 0.5*width ]; break;
				case 2: labelX = [ 0.33*width, 0.67*width]; break;
				case 3: labelX = [ 0.25*width, 0.55*width, 0.8*width]; break;
				case 4: labelX = [ 0.2*width, 0.43*width, 0.63*width, 0.84*width]; break;
				case 5: labelX = [ 0.12*width, 0.27*width, 0.43*width, 0.59*width, 0.84*width]; break;
				case 6: labelX = [ 0.08*width, 0.22*width, 0.36*width, 0.50*width, 0.64*width, 0.88*width]; break;
				default: break;
			}
        } else {
	        // lots of vertical room, let's do vertical layout 
        	var vroom = height - top;
        	var vfontmax = Math.round(vroom/numFields);
        	var hfontmax = Math.round(width*(2.0/3.0));
        	labelX = [ Math.round(width*(1.15/3.0)) - 3, Math.round(width*(1.15/3.0)) + 3 ];
        	mValueFont = selectFont(dc, hfontmax, vfontmax);
        	var dimensions = dc.getTextDimensions(testString, mValueFont);
        	// dimensions[1] will have the height we need to space things out by
			// silly, but easiest way to do this is to simply handle all scenarios (1 field, 2 field, 3 fields, etc...) manually
			switch (numFields) {
				case 1: labelY = [ top ]; break;
				case 2: labelY = [ top, top + dimensions[1]]; break;
				case 3: labelY = [ top, top + dimensions[1], top + dimensions[1]*2 ]; break;
				case 4: labelY = [ top, top + dimensions[1], top + dimensions[1]*2, top + dimensions[1]*3 ]; break;
				case 5: labelY = [ top, top + dimensions[1], top + dimensions[1]*2, top + dimensions[1]*3, top+dimensions[1]*4 ]; break;
				case 6: labelY = [ top, top + dimensions[1], top + dimensions[1]*2, top + dimensions[1]*3, top+dimensions[1]*4, top+dimensions[1]*5 ]; break;
				default: break;
			}
        	vertical = true;
        }
        
        // fudge code to make sure that the label font is NEVER bigger than (or equal to) the value font ... unless they both end up being XTINY (0)
        while (mLabelFont >= mValueFont && mLabelFont>0) {
        	mLabelFont = mLabelFont - 1;
       	}
        
//        labelView.setText(Rez.Strings.label);
//        labelView.setText(mLabelDebug);
//        return true;
    }

    // plot area for graph mode: a small border all round, pulled in further on
    // the sides of the field that are clipped by a round screen
    function layoutGraph(dc as Graphics.Dc, width, height) {
    	var left = 5;
    	var right = 8;
    	var top = 4;
    	var bottom = 4;
    	var flags = getObscurityFlags();
    	if (flags & OBSCURE_LEFT) { left = left + width / 10; }
    	if (flags & OBSCURE_RIGHT) { right = right + width / 10; }
    	if (flags & OBSCURE_TOP) { top = top + height / 8; }
    	if (flags & OBSCURE_BOTTOM) { bottom = bottom + height / 8; }

    	// a field that spans the whole screen width gets a right-hand column showing one text field:
    	// the one in position 1, or absolute speed if nothing is in position 1
    	mColField = -1;
    	if (width >= System.getDeviceSettings().screenWidth - 4 && height >= 30) {
    		mColField = 3;
    		for (var f = 0; f < whichFields.size(); f++) {
    			if (mPositions[f] == 1) {
    				mColField = f;
    			}
    		}
    		var colW = width * 3 / 10;
    		mColX = width - right - colW;
    		var labelH = dc.getFontHeight(Graphics.FONT_XTINY);
    		mColFont = Graphics.FONT_XTINY;
    		for (var i = fonts.size() - 1; i > 0; i--) {
    			var dim = dc.getTextDimensions("888", fonts[i]);
    			if (dim[0] <= colW - 6 && dim[1] <= height - labelH) {
    				mColFont = fonts[i];
    				break;
    			}
    		}
    		right = right + colW + 10; // graph border lines up with the built-in Edge graph fields
    	}
    	mGraphX = left;
    	mGraphY = top;
    	mGraphW = width - left - right;
    	mGraphH = height - top - bottom;
    }

    // the simulator demo build always shows the graph
    (:noGraphDemo)
    function demoBuild() { return false; }
    (:graphDemo)
    function demoBuild() { return true; }

    // record one column of radar targets per compute() call, whether or not the activity timer is running
    (:noGraphDemo)
    function sampleGraph() {
    	mGraph.addSample(mFitContributor.bikeRadar.getRadarInfo());
    }

    // simulator demo build only (demo.jungle): synthetic traffic so the graph can be checked without a radar
    (:graphDemo)
    function sampleGraph() {
    	mDemoT = mDemoT + 1;
    	var ranges = [0, 0, 0, 0, 0, 0, 0, 0];
    	var threats = [0, 0, 0, 0, 0, 0, 0, 0];
    	var n = 0;
    	// each car: [start second within a 40 s cycle, closing speed m/s, entry range m]
    	var cars = [[0, 6, 140], [9, 11, 140], [22, 4, 90], [27, 9, 140]];
    	for (var c = 0; c < cars.size(); c++) {
    		var age = (mDemoT - cars[c][0]) % 40;
    		if (age < 0) { age = age + 40; }
    		var r = cars[c][2] - age * cars[c][1];
    		if (r > 2 && n < 8) {
    			ranges[n] = r;
    			threats[n] = cars[c][1] > 8 ? 2 : 1;
    			n++;
    		}
    	}
    	mGraph.addRanges(ranges, threats);
    }

    function compute(info) {
        mFitContributor.compute(info);
        if (mGraph != null) {
        	sampleGraph();
        }
        // see if we need to update fonts
        var newtotalDigits = countDigits(whichFields[0]*mFitContributor.count)+countDigits(whichFields[1]*mFitContributor.lapcount);
        if (newtotalDigits > totalDigits) {
        	totalDigits = totalDigits + 1;
        	testString = testString + "8"; // concatenate a digit onto the test string
        	needLayout = true;
        }
    }

    // Display the value you computed here. This will be called
    // once a second when the data field is visible.
    function onUpdate(dc) {
    	// before we do anything else
    	// let's prep the display strings
    	var countstr;
    	var lapstr;
    	var spdstr;
    	var absstr;
		var laststr;
		var diststr;
    	var unitsstr;
		var dunitsstr;
    	
    	if (mFitContributor.disabled) {
    		countstr = "--";
    		lapstr = "--";
    		spdstr = "--";
    		absstr = "--";
			laststr = "--";
			diststr = "--";
    		unitsstr = " "; 
			dunitsstr = " ";
    	} else {
    		countstr = mFitContributor.count.format("%d");
    		lapstr = mFitContributor.lapcount.format("%d");
    		spdstr = mFitContributor.approachspd.format("%d");
    		absstr = mFitContributor.absolutespd.format("%d");
			laststr = mFitContributor.lastspd.format("%d");
			diststr = mFitContributor.dist.format("%d");
    		unitsstr = metric?"kph":"mph"; 
    		dunitsstr = metric?"m":"ft"; 
		}
		
		// see if we need to redo the layout (b/c font size needs to change)
		if (needLayout) {
		  needLayout = false;
		  onLayout(dc);
		}    	

        // Set the colors
        var bgColor = getBackgroundColor();
        var fgColor = Graphics.COLOR_WHITE;
        var lblColor = Graphics.COLOR_ORANGE;
        if (bgColor == Graphics.COLOR_WHITE) {
            fgColor = Graphics.COLOR_BLACK;
            lblColor = Graphics.COLOR_LT_GRAY;
        }
        // The following two lines are probably unnecessary b/c View.onUpdate(dc) does this ... but JUST IN CASE...
        dc.setColor(fgColor, bgColor);
        dc.clear();

        if (mGraph != null) {
        	drawGraph(dc, fgColor, bgColor, lblColor, [countstr, lapstr, spdstr, absstr, laststr, diststr], ["", "", unitsstr, unitsstr, unitsstr, dunitsstr]);
        	return;
        }

        // flag var for displaying units at appropriate place(s)
        var speedflag = false;
		var distflag = false;

		// Now let's handle the direct drawing of text ... do the labels first
		if (vertical) {
	    	// labels first
	    	dc.setColor(lblColor, Graphics.COLOR_TRANSPARENT);
	    	var i;
	    	var labeli = 0;
	    	for (var n=0; n<displayedFields.size(); n++) {
	    	  i = displayedFields[n];
	    	  if (whichFields[i] == 1) {
	    	    dc.drawText(labelX[0], labelY[labeli], mLabelFont, mLabels[i], Graphics.TEXT_JUSTIFY_RIGHT);
	    	    labeli = labeli + 1;
	    	  }
	    	}
	        
	        // Now let's draw the values
	        dc.setColor(fgColor, Graphics.COLOR_TRANSPARENT);
	        var valuei = 0;
	        for (var n=0; n<displayedFields.size(); n++) {
	          i = displayedFields[n];
	    	  if (whichFields[i] == 1) {
	    	  	var valstr;
	    	  	switch(i) {
	    	  		case 0: valstr = countstr; speedflag = false; break;
	    	  		case 1: valstr = lapstr; speedflag = false; break;
	    	  		case 2: valstr = spdstr; speedflag = true; break;
	    	  		case 3: valstr = absstr; speedflag = true; break;
					case 4: valstr = laststr; speedflag = true; break;
					case 5: valstr = diststr; speedflag = false; distflag = true; break;
	    	  		default: valstr = countstr; break;
	    	  	}
	    	    dc.drawText(labelX[1], labelY[valuei], mValueFont, valstr, Graphics.TEXT_JUSTIFY_LEFT);
	    	    if (speedflag) {
	    	    	// calculate location for units immediately right of speed value
				   	var dimensions = dc.getTextDimensions(valstr, mValueFont);	    	    	
	    	    	dc.drawText(labelX[1]+dimensions[0]+3, labelY[valuei], mUnitsFont, unitsstr, Graphics.TEXT_JUSTIFY_LEFT);
	    	    }
	    	    if (distflag) {
	    	    	// calculate location for units immediately right of speed value
				   	var dimensions = dc.getTextDimensions(valstr, mValueFont);	    	    	
	    	    	dc.drawText(labelX[1]+dimensions[0]+3, labelY[valuei], mUnitsFont, dunitsstr, Graphics.TEXT_JUSTIFY_LEFT);
	    	    }
	    	    valuei = valuei + 1;
	    	  }
	    	}
	    } else {
	    	// labels first
	    	dc.setColor(lblColor, Graphics.COLOR_TRANSPARENT);
	    	var i;
	    	var labeli = 0;
	    	for (var n=0; n<displayedFields.size(); n++) {
	    	  i = displayedFields[n];
	    	  if (whichFields[i] == 1) {
	    	    dc.drawText(labelX[labeli], labelY[0], mLabelFont, mLabels[i], Graphics.TEXT_JUSTIFY_CENTER);
	    	    labeli = labeli + 1;
	    	  }
	    	}
	        
	        // Now let's draw the values
	        dc.setColor(fgColor, Graphics.COLOR_TRANSPARENT);
	        var valuei = 0;
	        for (var n=0; n<displayedFields.size(); n++) {
	          i = displayedFields[n];
	    	  if (whichFields[i] == 1) {
	    	  	var valstr;
	    	  	switch(i) {
	    	  		case 0: valstr = countstr; speedflag = false; break;
	    	  		case 1: valstr = lapstr; speedflag = false; break;
	    	  		case 2: valstr = spdstr; speedflag = true; break;
	    	  		case 3: valstr = absstr; speedflag = true; break;
					case 4: valstr = laststr; speedflag = true; break;
					case 5: valstr = diststr; speedflag = false; distflag = true; break;
	    	  		default: valstr = countstr; speedflag = false; break;
	    	  	}
	    	    dc.drawText(labelX[valuei], labelY[1], mValueFont, valstr, Graphics.TEXT_JUSTIFY_CENTER);
	    	    if (speedflag) {
	    	    	// calculate location for units immediately below speed value
				   	var fh = dc.getFontHeight(mValueFont);	    	    	
	    	    	dc.drawText(labelX[valuei], labelY[1] + fh - 5, mUnitsFont, unitsstr, Graphics.TEXT_JUSTIFY_CENTER);
	    	    }
	    	    if (distflag) {
	    	    	// calculate location for units immediately below speed value
				   	var fh = dc.getFontHeight(mValueFont);	    	    	
	    	    	dc.drawText(labelX[valuei], labelY[1] + fh - 5, mUnitsFont, dunitsstr, Graphics.TEXT_JUSTIFY_CENTER);
	    	    }
	    	    valuei = valuei + 1;
	    	  }
	    	}
	    }
    }
    
    // values[] and units[] hold the display strings for each text field (same indexes as whichFields)
    function drawGraph(dc, fgColor, bgColor, lblColor, values as Lang.Array<Lang.String>, units as Lang.Array<Lang.String>) {
    	if (mGraphW <= 0) {
    		layoutGraph(dc, dc.getWidth(), dc.getHeight());
    	}
    	var gridColor = (bgColor == Graphics.COLOR_WHITE) ? Graphics.COLOR_LT_GRAY : Graphics.COLOR_DK_GRAY;
    	mGraph.draw(dc, mGraphX, mGraphY, mGraphW, mGraphH, fgColor, gridColor, metric);

    	var font = Graphics.FONT_XTINY;
    	var fh = dc.getFontHeight(font);
    	if (mGraph.noRadar()) {
    		dc.setColor(fgColor, Graphics.COLOR_TRANSPARENT);
    		dc.drawText(mGraphX + mGraphW / 2, mGraphY + (mGraphH - fh) / 2, font, "No radar", Graphics.TEXT_JUSTIFY_CENTER);
    	}

    	// right-hand column on full-width fields: label on top, large value below
    	if (mColField >= 0) {
    		var colW = dc.getWidth() - mColX;
    		var cx = mColX + colW / 2;
    		dc.setColor(lblColor, Graphics.COLOR_TRANSPARENT);
    		dc.drawText(cx, 0, font, mLabelsTHREE[mColField], Graphics.TEXT_JUSTIFY_CENTER);
    		dc.setColor(fgColor, Graphics.COLOR_TRANSPARENT);
    		var vy = fh + (dc.getHeight() - fh) / 2;
    		dc.drawText(cx, vy, mColFont, values[mColField], Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    		if (units[mColField].length() > 0) {
    			var vw = dc.getTextWidthInPixels(values[mColField], mColFont);
    			dc.drawText(cx + vw / 2 + 2, dc.getHeight() - fh - 1, font, units[mColField], Graphics.TEXT_JUSTIFY_LEFT);
    		}
    	}

    	// the other selected text fields, in the chosen order, along the bottom edge (far range, oldest data);
    	// fields that don't fit in the width are left off
    	if (mGraphH > fh * 2) {
    		var line = "";
    		for (var n = 0; n < displayedFields.size(); n++) {
    			var f = displayedFields[n];
    			if (f == mColField) {
    				continue;
    			}
    			var item = mLabelsTHREE[f] + " " + values[f] + units[f];
    			var next = line.length() == 0 ? item : line + "  " + item;
    			if (dc.getTextWidthInPixels(next, font) > mGraphW - 6) {
    				break;
    			}
    			line = next;
    		}
    		if (line.length() > 0) {
    			dc.setColor(fgColor, bgColor); // solid background so the text stays readable over the plot
    			dc.drawText(mGraphX + 2, mGraphY + mGraphH - fh - 1, font, line, Graphics.TEXT_JUSTIFY_LEFT);
    		}
    	}
    }

    // activity has ended
    // handle resetting count to 0 after activity has ended
    function onTimerReset() {
    	mFitContributor.onTimerReset();
    }
    
    // simply reset the lapcount ... lap data already written out once per second (per documentation) overwriting previous lap message ... this is the way it's supposed to work!
    function onTimerLap() {
    	mFitContributor.onTimerLap();
    }
    

}
