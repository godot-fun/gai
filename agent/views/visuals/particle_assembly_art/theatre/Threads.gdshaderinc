// Shared by the fabric and the live narrow band pinned to the conversation.
// history: dye, coverage, unwind/mend, motif. shuttle: dye, row, progress, tension.
uniform vec4 history[16];
uniform vec4 shuttles[6];
uniform int shuttle_count;
uniform int signature;
uniform int row_count;

vec3 dye(float kind) {
	if (kind==0.0) { return IVORY; }
	if (kind==1.0) { return vec3(0.53,0.40,1.0); }
	if (kind==2.0) { return JADE; }
	if (kind==3.0) { return GOLD; }
	if (kind==4.0) { return AZURE; }
	if (kind==5.0) { return ROSE; }
	if (kind==6.0) { return ICE; }
	return IVORY;
}

vec3 thread_color(vec4 row) {
	if (row.z<0.0) { return SCARLET; }
	return mix(dye(row.x),IVORY,row.z);
}
