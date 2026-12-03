/* -*- Mode: C++; tab-width: 4; indent-tabs-mode: nil; c-basic-offset: 4 -*- */
/*
 * BambooZIP 的 peony-qt(UKUI 文件管理器)右键菜单插件
 *
 * Copyright (C) 2026 Free Software Foundation, Inc.
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; either version 2 of the License, or
 * (at your option) any later version.
 */

#ifndef PEONY_BAMBOOZIP_PLUGIN_H
#define PEONY_BAMBOOZIP_PLUGIN_H

#include <QObject>
#include <QAction>
#include <QIcon>
#include <QList>
#include <QString>
#include <QStringList>

#include "peony-qt/plugin-iface.h"
#include "peony-qt/menu-plugin-iface.h"

class PeonyBamboozipPlugin : public QObject, public Peony::MenuPluginInterface
{
    Q_OBJECT
    Q_INTERFACES(Peony::MenuPluginInterface)
    Q_PLUGIN_METADATA(IID "org.ukui.peony-qt.plugin-iface.MenuPluginInterface")

public:
    explicit PeonyBamboozipPlugin (QObject *parent = nullptr);

    Peony::PluginInterface::PluginType pluginType() override {
        return Peony::PluginInterface::MenuPlugin;
    }
    const QString name() override { return QStringLiteral ("BambooZIP Compress Plugin"); }
    const QString description() override {
        return QStringLiteral ("One-click compress actions powered by BambooZIP");
    }
    const QIcon icon() override { return QIcon::fromTheme (QStringLiteral ("bamboozip")); }
    void setEnable(bool enable) override { m_enabled = enable; }
    bool isEnable() override { return m_enabled; }

    QString testPlugin() override { return QStringLiteral ("ok"); }

    QList<QAction *> menuActions(Peony::MenuPluginInterface::Types types,
                                 const QString                   &uri,
                                 const QStringList               &selectionUris) override;

private:
    bool m_enabled = true;
};

#endif /* PEONY_BAMBOOZIP_PLUGIN_H */
