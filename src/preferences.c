/* -*- Mode: C; tab-width: 8; indent-tabs-mode: t; c-basic-offset: 8 -*- */

/*
 *  Engrampa
 *
 *  Copyright (C) 2001, 2003 Free Software Foundation, Inc.
 *
 *  This program is free software; you can redistribute it and/or modify
 *  it under the terms of the GNU General Public License as published by
 *  the Free Software Foundation; either version 2 of the License, or
 *  (at your option) any later version.
 *
 *  This program is distributed in the hope that it will be useful,
 *  but WITHOUT ANY WARRANTY; without even the implied warranty of
 *  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 *  GNU General Public License for more details.
 *
 *  You should have received a copy of the GNU General Public License
 *  along with this program; if not, write to the Free Software
 *  Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
 */

#include <string.h>
#include "typedefs.h"
#include "preferences.h"
#include "fr-init.h"
#include "file-utils.h"
#include "fr-window.h"

/*
 * 注意: 曾经有一次性迁移函数, 把旧 engrampa schema(org.mate.engrampa)的
 * 命名模板/预设密码拷贝到新 schema。已删除(真机事故实证):
 * 麒麟预装 engrampa 1.24.0 的 org.mate.engrampa.dialogs.batch-add
 * 只有 default-extension/other-options/volume-size 三个键,
 * 对不存在的键调 g_settings_get_string 走 GLib g_error(fatal) → 启动即崩。
 * 而旧 schema 在真实世界(engrampa 官方任何版本)从未有过这两个键,
 * 迁移在真实世界永远拷不到值, 只制造崩溃面。若未来需要, 必须
 * g_settings_schema_has_key() 双守卫(键存在才读)后重新引入。
 */

void
pref_util_save_window_geometry (GtkWindow  *window,
				const char *dialog_id)
{
	char *schema;
	GSettings *settings;
	int width;
	int height;

	schema = g_strconcat (ENGRAMPA_SCHEMA_DIALOGS, ".", dialog_id, NULL);
	settings = g_settings_new (schema);

	gtk_window_get_size (window, &width, &height);
	g_settings_set_int (settings, "width", width);
	g_settings_set_int (settings, "height", height);
	g_object_unref (settings);
	g_free (schema);
}

void
pref_util_restore_window_geometry (GtkWindow  *window,
				   const char *dialog_id)
{
	char *schema;
	GSettings *settings;
	int width;
	int height;

	schema = g_strconcat (ENGRAMPA_SCHEMA_DIALOGS, ".", dialog_id, NULL);
	settings = g_settings_new (schema);

	width = g_settings_get_int (settings, "width");
	height = g_settings_get_int (settings, "height");
	if ((width != -1) && (height != 1))
		gtk_window_set_default_size (window, width, height);

	gtk_window_present (window);

	g_object_unref (settings);
	g_free (schema);
}
