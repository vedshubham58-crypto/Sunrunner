shader_type sky;
// Golden-hour sky: four-stop gradient, sun disc with halo, thin cirrus bands.
// dusk 0..1 darkens and reddens everything as the sun sinks.

#include "res://scripts/skycol.gdshaderinc"

void sky() {
	COLOR = sky_col(EYEDIR, 0.0); // no TIME: a moving sky would redraw the reflection map every frame
}
