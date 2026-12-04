#!/usr/bin/env python3
"""Generate a minimal native iOS or Android project from AppCraft project.json."""
from __future__ import annotations
import argparse
import json
import re
from pathlib import Path
from typing import Any


def safe_swift(value: Any) -> str:
    return json.dumps(str(value), ensure_ascii=False)


def safe_identifier(value: str, fallback: str = "generated.app") -> str:
    value = re.sub(r"[^A-Za-z0-9_.]", ".", value or "")
    value = re.sub(r"\.+", ".", value).strip(".")
    return value if value and "." in value else fallback


def color(value: Any, fallback: str) -> str:
    if isinstance(value, str) and re.fullmatch(r"#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?", value):
        return value
    return fallback


def swift_ident(value: str, prefix: str = "v") -> str:
    cleaned = re.sub(r"[^A-Za-z0-9_]", "_", value or "")
    if not cleaned or not re.match(r"[A-Za-z_]", cleaned):
        cleaned = f"{prefix}_{cleaned}"
    return cleaned


def swift_string_expression(value: Any, variable_map: dict[str, str]) -> str:
    if isinstance(value, str):
        return safe_swift(value)
    if isinstance(value, (int, float)):
        return safe_swift(str(value))
    if isinstance(value, dict):
        opcode = value.get("opcode")
        inputs = value.get("inputs") or {}
        if opcode == "var_get":
            var = variable_map.get(str(inputs.get("VAR_NAME", "")))
            return f"String(Int({var}))" if var else safe_swift("0")
        if opcode == "op_join_text":
            a = swift_string_expression(inputs.get("A", ""), variable_map)
            b = swift_string_expression(inputs.get("B", ""), variable_map)
            return f"({a} + {b})"
    return safe_swift(value)


def swift_element(element: dict[str, Any], dynamic_text: str | None = None, button_action: str = "") -> str:
    kind = str(element.get("type", "Text"))
    frame = element.get("frame") or {}
    style = element.get("style") or {}
    x = float(frame.get("x", 0)); y = float(frame.get("y", 0))
    w = max(24.0, float(frame.get("width", 120))); h = max(24.0, float(frame.get("height", 48)))
    text = dynamic_text or safe_swift(style.get("text", kind))
    fg = color(style.get("textColor"), "#FFFFFF")
    bg = color(style.get("backgroundColor"), "#00000000")
    size = min(72.0, max(10.0, float(style.get("fontSize", 17))))
    radius_data = style.get("cornerRadius", 8)
    if isinstance(style.get("borderRadius"), dict):
        radius_data = style["borderRadius"].get("tl", radius_data)
    radius = max(0.0, min(100.0, float(radius_data)))
    frame_mod = f".frame(width: {w:.2f}, height: {h:.2f}).position(x: {x + w/2:.2f}, y: {y + h/2:.2f})"
    if kind in ("Heading", "Text", "Label"):
        weight = ".bold" if kind == "Heading" or style.get("fontWeight") == "bold" else ".regular"
        view = f"Text({text}).font(.system(size: {size:.1f}, weight: {weight})).foregroundColor(Color(hex: {safe_swift(fg)})).multilineTextAlignment(.center){frame_mod}"
    elif kind == "Button":
        view = (f"Button(action: {{ {button_action} }}) {{ Text({text}).font(.system(size: {size:.1f}, weight: .semibold)).foregroundColor(Color(hex: {safe_swift(fg)})).frame(maxWidth: .infinity, maxHeight: .infinity) }}"
                f".buttonStyle(.plain).background(Color(hex: {safe_swift(bg)})).clipShape(RoundedRectangle(cornerRadius: {radius:.1f})){frame_mod}")
    elif kind == "TextField":
        view = f"TextField({text}, text: .constant(\"\")).textFieldStyle(.roundedBorder){frame_mod}"
    elif kind == "Toggle":
        view = f"Toggle({text}, isOn: .constant(false)).tint(Color(hex: {safe_swift(fg)})){frame_mod}"
    elif kind == "Slider":
        view = f"Slider(value: .constant(0.5), in: 0...1){frame_mod}"
    elif kind == "Image":
        symbol = safe_swift(style.get("systemImage", "photo"))
        view = f"Image(systemName: {symbol}).resizable().scaledToFit().foregroundColor(Color(hex: {safe_swift(fg)})){frame_mod}"
    elif kind == "Divider":
        view = f"Rectangle().fill(Color(hex: {safe_swift(bg if bg != '#00000000' else '#64748B')})).frame(width: {w:.2f}, height: 1).position(x: {x+w/2:.2f}, y: {y+h/2:.2f})"
    else:
        view = f"Text({text}).foregroundColor(Color(hex: {safe_swift(fg)})){frame_mod}"
    return view


def generate_ios(project: dict[str, Any], out: Path) -> None:
    meta = project.get("projectMeta") or {}
    name = str(meta.get("name", "GeneratedApp"))
    bundle_id = safe_identifier(str(meta.get("bundleId", "com.appcraft.generated")))
    version = str(meta.get("versionName", "1.0.0"))
    build = int(meta.get("versionCode", 1))
    screens = project.get("screens") or []
    if not screens:
        raise ValueError("project.json must contain at least one screen")
    viewport = meta.get("referenceViewport") or {"width": 390, "height": 844}
    vw = max(200.0, float(viewport.get("width", 390))); vh = max(300.0, float(viewport.get("height", 844)))

    screen_structs: list[str] = []
    screen_names: list[str] = []
    for index, screen in enumerate(screens):
        struct_name = f"GeneratedScreen{index}"
        screen_names.append(struct_name)
        elements = screen.get("elements") or []
        variables = screen.get("variables") or []
        variable_map: dict[str, str] = {}
        state_lines: list[str] = []
        for variable in variables:
            variable_key = str(variable.get("name", variable.get("id", "value")))
            var_name = "var_" + swift_ident(str(variable.get("id", variable_key)), "value")
            variable_map[variable_key] = var_name
            initial = variable.get("initialValue", 0)
            if isinstance(initial, bool):
                state_lines.append(f"@State private var {var_name}: Bool = {'true' if initial else 'false'}")
            elif isinstance(initial, (int, float)):
                state_lines.append(f"@State private var {var_name}: Double = {float(initial):.4f}")
            else:
                state_lines.append(f"@State private var {var_name}: String = {safe_swift(initial)}")

        text_targets: set[str] = set()
        for root in screen.get("blocks") or []:
            cursor = root
            depth = 0
            while isinstance(cursor, dict) and depth < 100:
                if cursor.get("opcode") == "ui_set_text":
                    text_targets.add(str((cursor.get("inputs") or {}).get("ELEMENT_ID", "")))
                cursor = cursor.get("next")
                depth += 1
        text_state_map: dict[str, str] = {}
        for element in elements:
            element_id = str(element.get("id", ""))
            if element_id in text_targets:
                state_name = "text_" + swift_ident(element_id, "element")
                text_state_map[element_id] = state_name
                initial_text = (element.get("style") or {}).get("text", "")
                state_lines.append(f"@State private var {state_name}: String = {safe_swift(initial_text)}")

        button_actions: dict[str, list[str]] = {}
        for root in screen.get("blocks") or []:
            if root.get("opcode") != "event_on_click":
                continue
            target = str((root.get("inputs") or {}).get("ELEMENT_ID", ""))
            if not target:
                continue
            actions: list[str] = []
            cursor = root.get("next")
            depth = 0
            while isinstance(cursor, dict) and depth < 100:
                opcode = cursor.get("opcode")
                inputs = cursor.get("inputs") or {}
                if opcode in ("var_change_by", "var_set"):
                    variable_key = str(inputs.get("VAR_NAME", ""))
                    var_name = variable_map.get(variable_key)
                    if var_name:
                        if opcode == "var_change_by":
                            delta = float(inputs.get("DELTA", 1))
                            actions.append(f"{var_name} += {delta:.4f}")
                        else:
                            actions.append(f"{var_name} = {float(inputs.get('VALUE', 0)):.4f}")
                elif opcode == "ui_set_text":
                    target_text = str(inputs.get("ELEMENT_ID", ""))
                    state_name = text_state_map.get(target_text)
                    if state_name:
                        actions.append(f"{state_name} = {swift_string_expression(inputs.get('TEXT', ''), variable_map)}")
                cursor = cursor.get("next")
                depth += 1
            button_actions[target] = actions

        elements_code = "\n                ".join(
            swift_element(
                element,
                dynamic_text=text_state_map.get(str(element.get("id", ""))),
                button_action="; ".join(button_actions.get(str(element.get("id", "")), []))
            )
            for element in sorted(elements, key=lambda e: int(e.get("zIndex", 0))) if element.get("visible", True)
        )
        background = color(screen.get("backgroundColor"), "#0F172A")
        states = "\n    ".join(state_lines)
        screen_structs.append(f'''struct {struct_name}: View {{
    {states}
    var body: some View {{
        GeometryReader {{ proxy in
            let scale = min(proxy.size.width / {vw:.2f}, proxy.size.height / {vh:.2f})
            ZStack(alignment: .topLeading) {{
                Color(hex: {safe_swift(background)})
                {elements_code}
            }}
            .frame(width: {vw:.2f}, height: {vh:.2f})
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .center)
        }}
        .ignoresSafeArea()
    }}
}}''')

    if len(screen_names) == 1:
        root_content = f"{screen_names[0]}()"
    else:
        tabs = "\n                ".join(f"{n}().tabItem {{ Text({safe_swift((screens[i] or {}).get('name', f'Screen {i+1}'))}) }}" for i, n in enumerate(screen_names))
        root_content = f"TabView {{\n                {tabs}\n            }}"

    swift_source = f'''import SwiftUI
import Foundation

@main
struct GeneratedProjectApp: App {{
    var body: some Scene {{
        WindowGroup {{ ContentView() }}
    }}
}}

struct ContentView: View {{
    var body: some View {{
        {root_content}
    }}
}}

{chr(10).join(screen_structs)}

extension Color {{
    init(hex: String) {{
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: clean).scanHexInt64(&value)
        let r, g, b, a: Double
        if clean.count == 8 {{
            r = Double((value >> 24) & 255) / 255
            g = Double((value >> 16) & 255) / 255
            b = Double((value >> 8) & 255) / 255
            a = Double(value & 255) / 255
        }} else {{
            r = Double((value >> 16) & 255) / 255
            g = Double((value >> 8) & 255) / 255
            b = Double(value & 255) / 255
            a = 1
        }}
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }}
}}
'''

    (out / "Sources").mkdir(parents=True, exist_ok=True)
    (out / "Sources" / "GeneratedProjectApp.swift").write_text(swift_source, encoding="utf-8")
    project_yml = f'''name: GeneratedProject
options:
  bundleIdPrefix: {bundle_id.split('.')[0]}
  deploymentTarget:
    iOS: "16.0"
targets:
  GeneratedProject:
    type: application
    platform: iOS
    sources:
      - path: Sources
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: {bundle_id}
        PRODUCT_NAME: GeneratedProject
        INFOPLIST_KEY_CFBundleDisplayName: {json.dumps(name, ensure_ascii=False)}
        INFOPLIST_KEY_CFBundleShortVersionString: "{version}"
        CURRENT_PROJECT_VERSION: "{build}"
        GENERATE_INFOPLIST_FILE: YES
        SWIFT_VERSION: 5.0
        IPHONEOS_DEPLOYMENT_TARGET: "16.0"
        TARGETED_DEVICE_FAMILY: "1,2"
'''
    (out / "project.yml").write_text(project_yml, encoding="utf-8")


def kotlin_ident(value: str, prefix: str = "v") -> str:
    cleaned = re.sub(r"[^A-Za-z0-9_]", "_", value or "")
    if not cleaned or not re.match(r"[A-Za-z_]", cleaned):
        cleaned = f"{prefix}_{cleaned}"
    return cleaned


def kotlin_string_expression(value: Any, variable_map: dict[str, str]) -> str:
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, (int, float)):
        return json.dumps(str(value), ensure_ascii=False)
    if isinstance(value, dict):
        opcode = value.get("opcode")
        inputs = value.get("inputs") or {}
        if opcode == "var_get":
            var = variable_map.get(str(inputs.get("VAR_NAME", "")))
            return f"{var}.toInt().toString()" if var else '"0"'
        if opcode == "op_join_text":
            a = kotlin_string_expression(inputs.get("A", ""), variable_map)
            b = kotlin_string_expression(inputs.get("B", ""), variable_map)
            return f"({a} + {b})"
    return json.dumps(str(value), ensure_ascii=False)


def generate_android(project: dict[str, Any], out: Path) -> None:
    meta = project.get("projectMeta") or {}
    name = str(meta.get("name", "Generated App"))
    package = safe_identifier(str(meta.get("bundleId", "com.appcraft.generated")))
    version = str(meta.get("versionName", "1.0.0"))
    build = int(meta.get("versionCode", 1))
    screens = project.get("screens") or []
    if not screens:
        raise ValueError("project.json must contain at least one screen")
    screen = next((s for s in screens if s.get("isInitial")), screens[0])
    background = color(screen.get("backgroundColor"), "#0F172A")

    declarations: list[str] = []
    add_views: list[str] = []
    variable_map: dict[str, str] = {}
    variable_declarations: list[str] = []
    for variable in screen.get("variables") or []:
        key = str(variable.get("name", variable.get("id", "value")))
        var_name = "var_" + kotlin_ident(str(variable.get("id", key)), "value")
        variable_map[key] = var_name
        initial = variable.get("initialValue", 0)
        if isinstance(initial, bool):
            variable_declarations.append(f"var {var_name} = {'true' if initial else 'false'}")
        elif isinstance(initial, (int, float)):
            variable_declarations.append(f"var {var_name} = {float(initial):.4f}")
        else:
            variable_declarations.append(f"var {var_name} = {json.dumps(str(initial), ensure_ascii=False)}")

    view_map: dict[str, str] = {}
    for index, element in enumerate(sorted(screen.get("elements") or [], key=lambda e: int(e.get("zIndex", 0)))):
        if not element.get("visible", True):
            continue
        kind = str(element.get("type", "Text"))
        frame = element.get("frame") or {}
        style = element.get("style") or {}
        x = max(0, int(float(frame.get("x", 0)))); y = max(0, int(float(frame.get("y", 0))))
        w = max(24, int(float(frame.get("width", 120)))); h = max(24, int(float(frame.get("height", 48))))
        text = str(style.get("text", kind)).replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ")
        safe_text = text.replace("$", "\\$")
        fg = color(style.get("textColor"), "#FFFFFF")
        bg = color(style.get("backgroundColor"), "#00000000")
        view_name = f"view{index}"
        view_map[str(element.get("id", ""))] = view_name
        if kind == "Button":
            declarations.append(f'val {view_name} = Button(this).apply {{ text = "{safe_text}" }}')
        elif kind == "Image":
            declarations.append(f'val {view_name} = TextView(this).apply {{ text = "▧"; textSize = 32f; gravity = Gravity.CENTER }}')
        elif kind == "TextField":
            declarations.append(f'val {view_name} = EditText(this).apply {{ hint = "{safe_text}" }}')
        elif kind == "Toggle":
            declarations.append(f'val {view_name} = Switch(this).apply {{ text = "{safe_text}" }}')
        elif kind == "Slider":
            declarations.append(f'val {view_name} = SeekBar(this)')
        elif kind == "Divider":
            line_color = bg if bg != "#00000000" else "#64748B"
            declarations.append(f'val {view_name} = View(this).apply {{ setBackgroundColor(Color.parseColor("{line_color}")) }}')
        else:
            weight = "Typeface.BOLD" if kind == "Heading" or style.get("fontWeight") == "bold" else "Typeface.NORMAL"
            font_size = min(72, max(10, float(style.get("fontSize", 17))))
            declarations.append(f'val {view_name} = TextView(this).apply {{ text = "{safe_text}"; textSize = {font_size}f; setTextColor(Color.parseColor("{fg}")); typeface = Typeface.create("sans-serif", {weight}); gravity = Gravity.CENTER }}')
        add_views.append(f'''root.addView({view_name}, FrameLayout.LayoutParams(dp({w}), dp({h})).apply {{ leftMargin = dp({x}); topMargin = dp({y}) }})''')

    listeners: list[str] = []
    for root_block in screen.get("blocks") or []:
        if root_block.get("opcode") != "event_on_click":
            continue
        target_id = str((root_block.get("inputs") or {}).get("ELEMENT_ID", ""))
        target_view = view_map.get(target_id)
        if not target_view:
            continue
        actions: list[str] = []
        cursor = root_block.get("next")
        depth = 0
        while isinstance(cursor, dict) and depth < 100:
            opcode = cursor.get("opcode")
            inputs = cursor.get("inputs") or {}
            if opcode in ("var_change_by", "var_set"):
                var_name = variable_map.get(str(inputs.get("VAR_NAME", "")))
                if var_name:
                    if opcode == "var_change_by":
                        actions.append(f"{var_name} += {float(inputs.get('DELTA', 1)):.4f}")
                    else:
                        actions.append(f"{var_name} = {float(inputs.get('VALUE', 0)):.4f}")
            elif opcode == "ui_set_text":
                target_text = view_map.get(str(inputs.get("ELEMENT_ID", "")))
                if target_text:
                    expr = kotlin_string_expression(inputs.get("TEXT", ""), variable_map)
                    actions.append(f"{target_text}.text = {expr}")
            elif opcode == "ui_alert":
                message = json.dumps(str(inputs.get("MESSAGE", "تم التنفيذ")), ensure_ascii=False)
                actions.append(f"Toast.makeText(this, {message}, Toast.LENGTH_SHORT).show()")
            elif opcode == "storage_set":
                key = json.dumps(str(inputs.get("KEY", "")), ensure_ascii=False)
                value = json.dumps(str(inputs.get("VALUE", "")), ensure_ascii=False)
                actions.append(f'getSharedPreferences("AppCraft", MODE_PRIVATE).edit().putString({key}, {value}).apply()')
            cursor = cursor.get("next")
            depth += 1
        listeners.append(f"{target_view}.setOnClickListener {{ { '; '.join(actions) } }}")

    source = f'''package {package}

import android.app.Activity
import android.os.Bundle
import android.graphics.Color
import android.graphics.Typeface
import android.view.Gravity
import android.view.View
import android.widget.*

class MainActivity : Activity() {{
    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()
    override fun onCreate(savedInstanceState: Bundle?) {{
        super.onCreate(savedInstanceState)
        title = {json.dumps(name, ensure_ascii=False)}
        val root = FrameLayout(this).apply {{ setBackgroundColor(Color.parseColor("{background}")) }}
        {chr(10).join(variable_declarations)}
        {chr(10).join(declarations)}
        {chr(10).join(add_views)}
        {chr(10).join(listeners)}
        setContentView(root)
    }}
}}
'''
    app = out / "app"
    (app / "src/main/java" / Path(*package.split("."))).mkdir(parents=True, exist_ok=True)
    (app / "src/main/java" / Path(*package.split(".")) / "MainActivity.kt").write_text(source, encoding="utf-8")
    manifest = f'''<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application android:theme="@android:style/Theme.Material.Light.NoActionBar" android:label="{name}" android:allowBackup="false">
        <activity android:name=".MainActivity" android:exported="true">
            <intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter>
        </activity>
    </application>
</manifest>
'''
    if "INTERNET" in (meta.get("permissions") or []):
        manifest = manifest.replace("<application", '<uses-permission android:name="android.permission.INTERNET"/>\n    <application')
    (app / "src/main/AndroidManifest.xml").write_text(manifest, encoding="utf-8")
    (app / "build.gradle.kts").write_text(f'''plugins {{
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}}

android {{
    namespace = "{package}"
    compileSdk = 35
    defaultConfig {{
        applicationId = "{package}"
        minSdk = 23
        targetSdk = 35
        versionCode = {build}
        versionName = "{version}"
    }}
}}
''', encoding="utf-8")
    (out / "settings.gradle.kts").write_text('''pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS); repositories { google(); mavenCentral() } }
rootProject.name = "GeneratedProject"
include(":app")
''', encoding="utf-8")
    (out / "build.gradle.kts").write_text('''plugins {
    id("com.android.application") version "8.6.1" apply false
    id("org.jetbrains.kotlin.android") version "2.0.20" apply false
}
''', encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--platform", choices=["ios", "android"], required=True)
    parser.add_argument("--input", required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()
    source = Path(args.input)
    if not source.is_file():
        raise SystemExit(f"Project file not found: {source}")
    project = json.loads(source.read_text(encoding="utf-8"))
    out = Path(args.output)
    out.mkdir(parents=True, exist_ok=True)
    if args.platform == "ios":
        generate_ios(project, out)
    else:
        generate_android(project, out)
    print(f"Generated {args.platform} project at {out}")


if __name__ == "__main__":
    main()
