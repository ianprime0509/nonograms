const std = @import("std");
const gobject_build = @import("gobject");

const version = @import("./build.zig.zon").version;

pub fn build(b: *std.Build) !void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const devel = optimize == .debug;
    const app_id = "dev.ianjohnson.Nonograms";

    const gobject = b.dependency("gobject", .{});
    const libpbn = b.dependency("libpbn", .{}).module("libpbn");

    const locale_dir: std.Build.InstallDir = .{ .custom = "share/locale" };
    const metainfo_dir: std.Build.InstallDir = .{ .custom = "share/metainfo" };
    const desktop_dir: std.Build.InstallDir = .{ .custom = "share/applications" };
    const icon_dir: std.Build.InstallDir = .{ .custom = "share/icons" };
    const dbus_service_dir: std.Build.InstallDir = .{ .custom = "share/dbus-1/services" };
    const build_options = b.addOptions();
    build_options.addOption(bool, "devel", devel);
    build_options.addOption([:0]const u8, "app_id", app_id);
    build_options.addOptionPathDirectory("locale_dir", b.graph.path(.deployed_prefix, locale_dir.custom));

    const mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    mod.addOptions("build_options", build_options);
    mod.addImport("libpbn", libpbn);
    mod.addImport("glib", gobject.module("glib2"));
    mod.addImport("gobject", gobject.module("gobject2"));
    mod.addImport("gio", gobject.module("gio2"));
    mod.addImport("gdk", gobject.module("gdk4"));
    mod.addImport("gtk", gobject.module("gtk4"));
    mod.addImport("cairo", gobject.module("cairo1"));
    mod.addImport("pango", gobject.module("pango1"));
    mod.addImport("pangocairo", gobject.module("pangocairo1"));
    mod.addImport("adw", gobject.module("adw1"));
    mod.addImport("libintl", b.dependency("libintl", .{}).module("libintl"));
    mod.addAnonymousImport("puzzles", .{ .root_source_file = b.path("puzzles/puzzles.zig") });

    const exe = b.addExecutable(.{
        .name = "nonograms",
        .root_module = mod,
    });
    const exe_install = b.addInstallArtifact(exe, .{});
    b.getInstallStep().dependOn(&exe_install.step);

    const install_translations = installTranslations(b, locale_dir);
    b.getInstallStep().dependOn(install_translations);
    // The share/locale directory must be created first, or the cache check for adding it as an
    // option value will fail.
    build_options.step.dependOn(install_translations);

    const metainfo = generateMetainfo(b);
    const metainfo_install = b.addInstallFileWithDir(metainfo, metainfo_dir, b.fmt("{s}.metainfo.xml", .{app_id}));
    b.getInstallStep().dependOn(&metainfo_install.step);

    const desktop = generateDesktop(b);
    const desktop_install = b.addInstallFileWithDir(desktop, desktop_dir, b.fmt("{s}.desktop", .{app_id}));
    b.getInstallStep().dependOn(&desktop_install.step);

    const dbus_service = generateDBusService(b, exe_install);
    const dbus_service_install = b.addInstallFileWithDir(dbus_service, dbus_service_dir, b.fmt("{s}.service", .{app_id}));
    b.getInstallStep().dependOn(&dbus_service_install.step);

    const scalable_icon = if (devel)
        b.path("data/icons/hicolor/scalable/apps/dev.ianjohnson.Nonograms.Devel.svg")
    else
        b.path("data/icons/hicolor/scalable/apps/dev.ianjohnson.Nonograms.svg");
    const scalable_icon_install = b.addInstallFileWithDir(scalable_icon, icon_dir, b.fmt("hicolor/scalable/apps/{s}.svg", .{app_id}));
    b.getInstallStep().dependOn(&scalable_icon_install.step);

    const symbolic_icon = b.path("data/icons/hicolor/symbolic/apps/dev.ianjohnson.Nonograms-symbolic.svg");
    const symbolic_icon_install = b.addInstallFileWithDir(symbolic_icon, icon_dir, b.fmt("hicolor/symbolic/apps/{s}-symbolic.svg", .{app_id}));
    b.getInstallStep().dependOn(&symbolic_icon_install.step);

    var gresources = gobject_build.buildCompileResources(gobject);
    const resources = gresources.addGroup("/dev/ianjohnson/Nonograms/");
    resources.addFile("metainfo.xml", metainfo, .{});
    resources.addFile("icons/scalable/actions/about-symbolic.svg", b.path("data/resources/icons/scalable/actions/about-symbolic.svg"), .{});
    resources.addFile("icons/scalable/actions/library-symbolic.svg", b.path("data/resources/icons/scalable/actions/library-symbolic.svg"), .{});
    resources.addFile("icons/scalable/actions/menu-symbolic.svg", b.path("data/resources/icons/scalable/actions/menu-symbolic.svg"), .{});
    resources.addFile("ui/color-button.ui", b.path("data/resources/ui/color-button.ui"), .{});
    resources.addFile("ui/color-picker.ui", b.path("data/resources/ui/color-picker.ui"), .{});
    resources.addFile("ui/view.ui", b.path("data/resources/ui/view.ui"), .{});
    resources.addFile("ui/window.ui", b.path("data/resources/ui/window.ui"), .{});
    mod.addImport("gresources", gresources.build(target));

    const test_step = b.step("test", "Run unit tests");

    const exe_test = b.addTest(.{
        .root_module = mod,
    });
    test_step.dependOn(&exe_test.step);

    for (linguas) |lingua| {
        const po_validate = b.addSystemCommand(&.{ "msgfmt", "--check", "-o", "/dev/null" });
        po_validate.addFileArg(b.path(b.fmt("po/{s}.po", .{lingua})));
        po_validate.expectExitCode(0);
        test_step.dependOn(&po_validate.step);
    }

    const metainfo_validate = b.addSystemCommand(&.{ "appstreamcli", "validate", "--no-net", "--strict" });
    metainfo_validate.addFileArg(metainfo);
    metainfo_validate.expectExitCode(0);
    test_step.dependOn(&metainfo_validate.step);

    const desktop_validate = b.addSystemCommand(&.{"desktop-file-validate"});
    desktop_validate.addFileArg(desktop);
    desktop_validate.expectExitCode(0);
    test_step.dependOn(&desktop_validate.step);

    // std.Build.Step.Run.setEnvironmentVariable does not support lazy path values. This is a
    // workaround for that.
    const exe_run = b.addSystemCommand(&.{"env"});
    exe_run.step.dependOn(b.getInstallStep());
    exe_run.addPrefixedDirectoryArg("XDG_DATA_HOME=", b.graph.path(.install_prefix, "share"));
    exe_run.addArtifactArg(exe);
    exe_run.addPassthruArgs();

    const exe_run_step = b.step("run", "Run the app");
    exe_run_step.dependOn(&exe_run.step);

    const run_xgettext = b.addSystemCommand(&.{
        "xgettext",
        "--package-name=Nonograms",
        "--package-version=" ++ version,
        "--copyright-holder=Nonograms contributors",
    });
    run_xgettext.addPrefixedFileArg("-f", b.path("po/POTFILES.in"));
    run_xgettext.addPrefixedFileArg("-o", b.path("po/dev.ianjohnson.Nonograms.pot"));

    const xgettext_step = b.step("xgettext", "Generate nonograms.pot using xgettext");
    xgettext_step.dependOn(&run_xgettext.step);
}

const linguas = linguas: {
    var ls: []const []const u8 = &.{};
    var lines = std.mem.splitScalar(u8, @embedFile("./po/LINGUAS"), '\n');
    while (lines.next()) |line| {
        const trimmed_line = std.mem.trim(u8, line, &std.ascii.whitespace);
        if (std.mem.startsWith(u8, trimmed_line, "#")) continue;
        var items = std.mem.tokenizeAny(u8, trimmed_line, &std.ascii.whitespace);
        while (items.next()) |item| {
            ls = ls ++ @as([]const []const u8, &.{item});
        }
    }
    break :linguas ls;
};

fn installTranslations(b: *std.Build, locale_dir: std.Build.InstallDir) *std.Build.Step {
    const install_translations = b.step("install-translations", "Install translations");
    for (linguas) |lingua| {
        const msgfmt = b.addSystemCommand(&.{"msgfmt"});
        msgfmt.addFileArg(b.path(b.fmt("po/{s}.po", .{lingua})));
        const mo = msgfmt.addPrefixedOutputFileArg("-o", "dev.ianjohnson.Nonograms.mo");
        const install = b.addInstallFileWithDir(mo, locale_dir, b.fmt("{s}/LC_MESSAGES/dev.ianjohnson.Nonograms.mo", .{lingua}));
        install_translations.dependOn(&install.step);
    }
    return install_translations;
}

fn generateMetainfo(b: *std.Build) std.Build.LazyPath {
    const base = b.path("data/dev.ianjohnson.Nonograms.metainfo.xml");

    const translate = b.addSystemCommand(&.{ "msgfmt", "--xml" });
    addPoDependencies(b, translate);
    translate.addPrefixedDirectoryArg("-d", b.path("po"));
    translate.addPrefixedFileArg("--template=", base);
    return translate.addPrefixedOutputFileArg("-o", "dev.ianjohnson.Nonograms.metainfo.xml");
}

fn generateDesktop(b: *std.Build) std.Build.LazyPath {
    const base = b.path("data/dev.ianjohnson.Nonograms.desktop");

    const translate = b.addSystemCommand(&.{ "msgfmt", "--desktop" });
    addPoDependencies(b, translate);
    translate.addPrefixedDirectoryArg("-d", b.path("po"));
    translate.addPrefixedFileArg("--template=", base);
    return translate.addPrefixedOutputFileArg("-o", "dev.ianjohnson.Nonograms.desktop");
}

fn addPoDependencies(b: *std.Build, run: *std.Build.Step.Run) void {
    for (linguas) |lingua| {
        run.addFileInput(b.path(b.fmt("po/{s}.po", .{lingua})));
    }
}

fn generateDBusService(b: *std.Build, exe_install: *std.Build.Step.InstallArtifact) std.Build.LazyPath {
    const mod = b.createModule(.{
        .root_source_file = b.path("build/generate_dbus_service.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const exe = b.addExecutable(.{
        .name = "generate_dbus_service",
        .root_module = mod,
    });
    const run = b.addRunArtifact(exe);
    run.addFileArg(b.graph.path(.deployed_bin, "nonograms"));
    // The output binary must be installed first, or the cache check for adding it as an argument
    // will fail.
    // TODO: this doesn't make much sense given the use of deployed_bin
    run.step.dependOn(&exe_install.step);
    return run.captureStdOut(.{});
}
