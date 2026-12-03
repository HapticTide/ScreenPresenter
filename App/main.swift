//
//  main.swift
//  ScreenPresenter
//
//  Created by Sun on 2026/12/3.
//
//  应用程序极简入口点
//

import AppKit
import ScreenPresenterUI

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
_ = NSApplicationMain(CommandLine.argc, CommandLine.unsafeArgv)
