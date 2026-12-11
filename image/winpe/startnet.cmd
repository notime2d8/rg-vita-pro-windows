@echo off
echo Starting Windows PE on the Vita Pro.
wpeinit
for %%d in (C D E F G H I J K L M N O P Q R T U V Y Z) do (
    if exist "%%d:\VITAPE.TAG" if exist "%%d:\deploy-vita-sd.cmd" (
        call "%%d:\deploy-vita-sd.cmd"
        goto :eof
    )
)
echo Vita Pro deployment media was not found. No deployment started.
