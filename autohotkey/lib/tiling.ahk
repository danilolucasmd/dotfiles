; Automatic tiling, after Hyprland's dwindle layout with the settings from the
; arch branch: force_split = 2 (a new window goes right or below) and
; preserve_split (a split keeps its direction until super+/ flips it).
;
; Every workspace and monitor pair has a binary tree. A leaf is a window; any
; other node is a split of its rectangle between `a` (left or top) and `b`.
; Nothing tries to follow each window event exactly. Events only ask for a
; Sync, which compares the trees with the windows that really exist, so a
; missed or repeated event cannot leave a hole behind.

class Tiler {
    static Gap := 10        ; between windows, and to the screen edge
    ; Programs that always float. Dialogs, fixed-size and always-on-top windows
    ; float without being listed.
    static FloatingApps := "i)^(Taskmgr|SnippingTool|1Password)\.exe$"

    static trees := Map()       ; "desktop id|monitor" -> {root, monitor, desktop, full}
                                ; full: the tile super+F has maximized, or 0
    static leaves := Map()      ; hwnd -> leaf
    static floating := Map()    ; hwnds floated by hand, or that refuse to move
    static focused := 0         ; last focused tiled window: the one to split
    static held := 0            ; window being dragged, left alone meanwhile

    static Start() {
        this.sync := ObjBindMethod(this, "SyncNow")
        ; A second pass: some windows have no desktop yet when they appear, and
        ; some apps put themselves back where they were last closed.
        this.again := ObjBindMethod(this, "SyncNow")
        this.callback := CallbackCreate(ObjBindMethod(this, "OnEvent"), , 7)
        ; Focus, drag start and end, minimize and restore, destroy/show/hide,
        ; and cloaking, which is how windows enter and leave a workspace.
        for range in [[0x3, 0x3], [0xA, 0xB], [0x16, 0x17], [0x8001, 0x8003], [0x8017, 0x8018]]
            DllCall("SetWinEventHook", "uint", range[1], "uint", range[2], "ptr", 0, "ptr", this.callback, "uint", 0, "uint", 0, "uint", 0, "ptr")
        this.Soon()
    }

    static OnEvent(hook, event, hwnd, object, child, thread, time) {
        if (object & 0xFFFFFFFF) || !hwnd
            return
        switch event & 0xFFFFFFFF {
            case 0x3:
                this.Focus(hwnd)
            case 0xA:
                this.held := hwnd
                return
            case 0xB:
                this.Dropped(hwnd)
                return
            case 0x8001:
                this.floating.Has(hwnd) && this.floating.Delete(hwnd)
                if !this.leaves.Has(hwnd)
                    return
            default:
                ; Controls inside windows raise these too.
                if DllCall("GetAncestor", "ptr", hwnd, "uint", 2, "ptr") != hwnd
                    return
        }
        this.Soon()
    }

    static Soon() {
        SetTimer(this.sync, -40)
        SetTimer(this.again, -400)
    }

    static SyncNow() {
        Critical
        for hwnd, leaf in this.leaves.Clone()
            if !this.Belongs(hwnd, leaf.tree)
                this.Remove(hwnd)
        for hwnd in AppWindows() {
            if this.leaves.Has(hwnd) || !this.Tileable(hwnd)
                continue
            desktop := this.DesktopOf(hwnd)
            if desktop != "" && desktop != "?"
                this.Insert(hwnd, this.Tree(desktop, MonitorOf(hwnd)), this.focused)
        }
        this.Focus(WinExist("A"))
        this.Layout()
    }

    ; Going to another tile ends a maximize, which would only be in its way.
    static Focus(hwnd) {
        if !this.leaves.Has(hwnd)
            return
        this.focused := hwnd
        tree := this.leaves[hwnd].tree
        if tree.full != hwnd
            tree.full := 0
    }

    ; Whether a tiled window is still there, on the workspace of its tree.
    static Belongs(hwnd, tree) {
        if !DllCall("IsWindow", "ptr", hwnd) || !DllCall("IsWindowVisible", "ptr", hwnd) || DllCall("IsIconic", "ptr", hwnd)
            return false
        desktop := this.DesktopOf(hwnd)
        return desktop = "?" || desktop = tree.desktop
    }

    static Tileable(hwnd) {
        try {
            if this.floating.Has(hwnd) || !(WinGetStyle(hwnd) & 0x40000)    ; not resizable
                return false
            if WinGetExStyle(hwnd) & 0x8                                    ; always on top
                return false
            if DllCall("GetWindow", "ptr", hwnd, "uint", 4, "ptr")          ; owned: a dialog
                return false
            return !(WinGetClass(hwnd) = "#32770" || WinGetProcessName(hwnd) ~= this.FloatingApps)
        }
        return false
    }

    ; The workspace id of a window: "" for none, "?" when Windows cannot say,
    ; as while Explorer restarts. "?" must not count as having moved.
    static DesktopOf(hwnd) {
        id := Buffer(16, 0)
        loop 2 {
            try {
                if !Desktops.public
                    Desktops.Connect()
                hr := DllCall(NumGet(NumGet(ComObjValue(Desktops.public), "ptr"), 4 * A_PtrSize, "ptr"), "ptr", Desktops.public, "ptr", hwnd, "ptr", id, "int")
                if hr = 0 {
                    text := Format("{:016X}{:016X}", NumGet(id, 0, "int64"), NumGet(id, 8, "int64"))
                    return text = "00000000000000000000000000000000" ? "" : text
                }
                if (hr & 0xFFFFFFFF) = 0x8002802B     ; not a window it tracks
                    return "?"
            }
            Desktops.public := 0
        }
        return "?"
    }

    static Tree(desktop, monitor) {
        key := desktop "|" monitor
        if !this.trees.Has(key)
            this.trees[key] := {root: 0, monitor: monitor, desktop: desktop, full: 0}
        return this.trees[key]
    }

    ; Splits `target` for a new window: side by side when it is wider than it is
    ; tall, stacked otherwise. `first` puts the new window left or on top.
    static Insert(hwnd, tree, target, first := false) {
        leaf := {hwnd: hwnd, tree: tree, parent: 0, x: 0, y: 0, w: 0, h: 0}
        if !tree.root
            tree.root := leaf
        else {
            if this.leaves.Has(target) && this.leaves[target].tree = tree
                old := this.leaves[target]
            else {
                old := tree.root
                while !old.HasProp("hwnd")
                    old := old.b
            }
            node := {tree: tree, parent: old.parent, wide: old.w > old.h, ratio: 0.5, x: 0, y: 0, w: 0, h: 0}
            node.a := first ? leaf : old
            node.b := first ? old : leaf
            this.Replace(old, node)
            old.parent := node, leaf.parent := node
        }
        this.leaves[hwnd] := leaf
        this.focused := hwnd
        tree.full := 0
        this.Measure(tree)
        ; Many apps reopen maximized, and a maximized neighbour would cover the
        ; new split.
        for other, its in this.leaves
            if its.tree = tree && DllCall("IsZoomed", "ptr", other)
                DllCall("ShowWindow", "ptr", other, "int", 4)
    }

    ; The other half of the split takes over the space.
    static Remove(hwnd) {
        leaf := this.leaves.Delete(hwnd)
        if leaf.tree.full = hwnd
            leaf.tree.full := 0
        if parent := leaf.parent {
            sibling := parent.a = leaf ? parent.b : parent.a
            this.Replace(parent, sibling)
            sibling.parent := parent.parent
            if this.focused = hwnd {
                while !sibling.HasProp("hwnd")
                    sibling := sibling.b
                this.focused := sibling.hwnd
            }
        } else
            leaf.tree.root := 0
        this.Measure(leaf.tree)
    }

    static Replace(old, new) {
        if !(parent := old.parent)
            old.tree.root := new
        else if parent.a = old
            parent.a := new
        else
            parent.b := new
    }

    static Measure(tree) {
        if !tree.root
            return
        monitor := tree.monitor <= MonitorGetCount() ? tree.monitor : MonitorGetPrimary()
        MonitorGetWorkArea(monitor, &l, &t, &r, &b)
        g := this.Gap
        this.Place(tree.root, l + g, t + g, r - l - 2 * g, b - t - 2 * g)
    }

    static Place(node, x, y, w, h) {
        node.x := x, node.y := y, node.w := w, node.h := h
        if node.HasProp("hwnd")
            return
        if node.wide {
            size := Round((w - this.Gap) * node.ratio)
            this.Place(node.a, x, y, size, h)
            this.Place(node.b, x + size + this.Gap, y, w - size - this.Gap, h)
        } else {
            size := Round((h - this.Gap) * node.ratio)
            this.Place(node.a, x, y, w, size)
            this.Place(node.b, x, y + size + this.Gap, w, h - size - this.Gap)
        }
    }

    ; Moves the windows that are not where their leaf says.
    static Layout() {
        for , tree in this.trees
            this.Measure(tree)
        for hwnd, leaf in this.leaves.Clone() {
            if hwnd = this.held || DllCall("IsZoomed", "ptr", hwnd) || CoversMonitor(hwnd)
                continue
            f := Frame(hwnd)
            ; The root's rectangle is the whole workspace inside the gaps.
            to := leaf.tree.full = hwnd ? leaf.tree.root : leaf
            if f.w <= 0 || (f.x = to.x && f.y = to.y && f.w = to.w && f.h = to.h)
                continue
            rect := Buffer(16, 0)
            DllCall("GetWindowRect", "ptr", hwnd, "ptr", rect)
            x := NumGet(rect, 0, "int"), y := NumGet(rect, 4, "int")
            w := NumGet(rect, 8, "int") - x, h := NumGet(rect, 12, "int") - y
            ; No z-order change, no activation, and no waiting on a hung app.
            moved := DllCall("SetWindowPos", "ptr", hwnd, "ptr", 0, "int", to.x + x - f.x, "int", to.y + y - f.y
                , "int", to.w + w - f.w, "int", to.h + h - f.h, "uint", 0x4014)
            ; Access denied: a program running as admin. It has to float.
            if !moved && A_LastError = 5 {
                this.floating[hwnd] := true
                this.Remove(hwnd)
                this.Soon()
            }
        }
    }

    static Swap(one, two) {
        a := this.leaves[one], b := this.leaves[two]
        a.hwnd := two, b.hwnd := one
        this.leaves[one] := b, this.leaves[two] := a
        this.Layout()
    }

    ; Moves one edge of a window to a coordinate, by changing the closest split
    ; on that side. False when the edge is the screen's.
    static MoveEdge(hwnd, edge, to) {
        wide := edge = "left" || edge = "right"
        node := this.leaves[hwnd]
        while parent := node.parent {
            if parent.wide = wide && node = (edge = "right" || edge = "bottom" ? parent.a : parent.b) {
                start := wide ? parent.x : parent.y
                size := (wide ? parent.w : parent.h) - this.Gap
                if edge = "left" || edge = "top"
                    to -= this.Gap
                parent.ratio := Min(Max((to - start) / size, 0.1), 0.9)
                this.Measure(parent.tree)
                return true
            }
            node := parent
        }
        return false
    }

    static Resize(hwnd, dw, dh) {
        leaf := this.leaves[hwnd]
        if leaf.tree.full = hwnd
            return
        if dw && !this.MoveEdge(hwnd, "right", leaf.x + leaf.w + dw)
            this.MoveEdge(hwnd, "left", leaf.x - dw)
        if dh && !this.MoveEdge(hwnd, "bottom", leaf.y + leaf.h + dh)
            this.MoveEdge(hwnd, "top", leaf.y - dh)
        this.Layout()
    }

    ; The end of a mouse drag. A resized window moves the splits around it; a
    ; moved one splits the window it was dropped on, on the pointer's side.
    static Dropped(hwnd) {
        Critical
        this.held := 0
        if !this.leaves.Has(hwnd)
            return
        leaf := this.leaves[hwnd], f := Frame(hwnd)
        full := leaf.tree.full = hwnd
        was := full ? leaf.tree.root : leaf
        if Abs(f.w - was.w) > 2 || Abs(f.h - was.h) > 2 {
            if full {       ; no split to move: it snaps back
                this.Soon()
                return
            }
            ; Each edge is read before any split moves.
            edges := [["left", f.x, leaf.x], ["right", f.x + f.w, leaf.x + leaf.w], ["top", f.y, leaf.y], ["bottom", f.y + f.h, leaf.y + leaf.h]]
            for edge in edges
                if Abs(edge[2] - edge[3]) > 2
                    this.MoveEdge(hwnd, edge[1], edge[2])
        } else {
            leaf.tree.full := 0
            MouseGetPos(&mx, &my)
            for other, its in this.leaves {
                if other = hwnd || its.tree.desktop != leaf.tree.desktop
                    continue
                if mx >= its.x && mx < its.x + its.w && my >= its.y && my < its.y + its.h {
                    this.Remove(hwnd)
                    first := its.w > its.h ? mx < its.x + its.w / 2 : my < its.y + its.h / 2
                    this.Insert(hwnd, its.tree, other, first)
                    break
                }
            }
            ; Dropped on another monitor with nothing under the pointer.
            monitor := MonitorAt(mx, my)
            if this.leaves[hwnd].tree = leaf.tree && monitor && monitor != leaf.tree.monitor {
                this.Remove(hwnd)
                this.Insert(hwnd, this.Tree(leaf.tree.desktop, monitor), 0)
            }
        }
        this.Soon()
    }
}

; Splitting to the side becomes stacking, and back.
ToggleSplit() {
    hwnd := ActiveWindow()
    if Tiler.leaves.Has(hwnd) && (parent := Tiler.leaves[hwnd].parent) {
        parent.wide := !parent.wide
        Tiler.Layout()
    }
}

ToggleFloating() {
    if !(hwnd := ActiveWindow())
        return
    if Tiler.leaves.Has(hwnd) {
        Tiler.floating[hwnd] := true
        Tiler.Remove(hwnd)
        MonitorGetWorkArea(MonitorOf(hwnd), &l, &t, &r, &b)
        w := Round((r - l) * 0.6), h := Round((b - t) * 0.7)
        if WinGetMinMax(hwnd) = 1
            WinRestore(hwnd)
        SetFrame(hwnd, l + (r - l - w) // 2, t + (b - t - h) // 2, w, h)
    } else if Tiler.floating.Has(hwnd)
        Tiler.floating.Delete(hwnd)
    Tiler.Soon()
}

; Fullscreen, whether by F11, a video or a game.
CoversMonitor(hwnd) {
    f := Frame(hwnd)
    MonitorGet(MonitorOf(hwnd), &l, &t, &r, &b)
    return f.x <= l && f.y <= t && f.x + f.w >= r && f.y + f.h >= b
}

MonitorAt(x, y) {
    loop MonitorGetCount() {
        MonitorGet(A_Index, &l, &t, &r, &b)
        if x >= l && x < r && y >= t && y < b
            return A_Index
    }
    return 0
}
