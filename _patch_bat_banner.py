# -*- coding: utf-8 -*-
from pathlib import Path

path = Path(r"C:\Office\Windows-System-App---Remove-Script\Remove-Apps.bat")
text = path.read_bytes().decode("cp1251")

banner = """
:action_banner
cls
echo.
echo  ============================================================
echo    Видалення хмарних додатків
echo  ============================================================
echo.
exit /b
"""

marker = ":show_app_line\r\n"
if banner.strip() not in text:
    if marker not in text:
        marker = ":show_app_line\n"
    text = text.replace(marker, banner + marker, 1)

text = text.replace(
    ":action_check_all\r\ncall :header\r\n",
    ":action_check_all\r\ncall :action_banner\r\n",
)
text = text.replace(
    ":action_check_all\ncall :header\n",
    ":action_check_all\ncall :action_banner\n",
)

count = 0
for name in [
    "onedrive", "skype", "teams", "gdrive", "copilot", "xbox", "phonelink",
    "bing", "news", "weather", "gethelp", "tips", "clipchamp", "linkedin", "todo",
]:
    for nl in ("\r\n", "\n"):
        old = f":action_remove_{name}{nl}call :header{nl}"
        new = f":action_remove_{name}{nl}call :action_banner{nl}"
        if old in text:
            text = text.replace(old, new)
            count += 1

if ":action_banner" not in text or count < 15:
    raise SystemExit(f"Patch incomplete (action sections updated: {count})")

path.write_bytes(text.encode("cp1251"))
print("OK: compact action_banner added, header replaced in removal flows")
