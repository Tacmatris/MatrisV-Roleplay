shared_script '@matrisv/anvil.lua'

fx_version 'cerulean'
game 'gta5'

author 'Korioz, MatrisV Roleplay'
description 'Personalmenu'
version '2.0'

dependency 'es_extended'

ui_page 'html/index.html'

files {
	'html/index.html',
	'html/style.css',
	'html/app.js',
	'html/fonts/archivo.woff2'
}

server_scripts {
	'@mysql-async/lib/MySQL.lua',
	'@es_extended/locale.lua',
	'config.lua',
	'server/main.lua'
}

client_scripts {
	'@es_extended/locale.lua',
	'locales/de.lua',
	'config.lua',
	'client/ui.lua',
	'client/main.lua',
	'client/other.lua'
}
