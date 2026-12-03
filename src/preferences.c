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
 * BambooZIP 首次启动的一次性迁移: 旧 engrampa schema(org.mate.engrampa)里
 * 用户已配置的命名模板与预设密码,在新 schema 值仍为默认时拷贝过来。
 * 旧 schema 属于可能共存的 engrampa,只读不写、不清理。
 */
/* BambooZIP: 首次启动时从旧 engrampa schema 一次性迁移命名模板/预设密码 */
void
bamboozip_migrate_legacy_settings (void)
{
	GSettingsSchemaSource  *source;
	GSettingsSchema        *legacy_schema = NULL;
	GSettings              *legacy = NULL;
	GSettings              *current;
	char                   *tmpl = NULL;
	char                   *pwd = NULL;

	source = g_settings_schema_source_get_default ();
	if (source == NULL)
		return;

	legacy_schema = g_settings_schema_source_lookup (source,
						         "org.mate.engrampa.dialogs.batch-add",
						         TRUE);
	if (legacy_schema == NULL)
		return;   /* 旧 engrampa 未安装或 schema 未编译,无事可做 */

	legacy = g_settings_new_full (legacy_schema, NULL, NULL);
	current = g_settings_new (ENGRAMPA_SCHEMA_BATCH_ADD);

	/* 仅在新值仍为默认时迁移(用户显式改过新值则以新值为准) */
	tmpl = g_settings_get_string (current, "naming-template");
	if ((tmpl != NULL) && (strcmp (tmpl, "${NAME}") == 0)) {
		char *legacy_tmpl = g_settings_get_string (legacy, "naming-template");
		if ((legacy_tmpl != NULL) && (*legacy_tmpl != '\0'))
			g_settings_set_string (current, "naming-template", legacy_tmpl);
		g_free (legacy_tmpl);
	}

	pwd = g_settings_get_string (current, "default-password");
	if ((pwd != NULL) && (*pwd == '\0')) {
		char *legacy_pwd = g_settings_get_string (legacy, "default-password");
		if ((legacy_pwd != NULL) && (*legacy_pwd != '\0'))
			g_settings_set_string (current, "default-password", legacy_pwd);
		g_free (legacy_pwd);
	}

	g_free (pwd);
	g_free (tmpl);
	g_object_unref (current);
	g_object_unref (legacy);
	g_settings_schema_unref (legacy_schema);
}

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
