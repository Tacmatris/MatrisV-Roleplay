shared_script "@matrisv/anvil.lua"
fx_version 'cerulean'
game 'gta5'

author 'OISS'
description 'Server Sided Audio'
version '4.8.6'

files { 
	"dlc_serversideaudio/oiss_ssa_vehaud_lspd_new.awc",
	"dlc_serversideaudio/oiss_ssa_vehaud_lssd_new.awc",
	"dlc_serversideaudio/oiss_ssa_vehaud_bcso_new.awc",
	"dlc_serversideaudio/oiss_ssa_vehaud_sahp_new.awc",
	"dlc_serversideaudio/oiss_ssa_vehaud_sahp_old.awc",
	"dlc_serversideaudio/oiss_ssa_vehaud_sahp_bike.awc",
	"dlc_serversideaudio/oiss_ssa_vehaud_lsfd_new.awc",
	"dlc_serversideaudio/oiss_ssa_vehaud_sanfire_new.awc",
	"data/serversideaudio_sounds.dat54.nametable",
	"data/serversideaudio_sounds.dat54.rel"
}

data_file "AUDIO_WAVEPACK" "dlc_serversideaudio"
data_file "AUDIO_SOUNDDATA" "data/serversideaudio_sounds.dat"