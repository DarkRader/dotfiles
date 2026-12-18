// Frosted-glass Raycast-style Text Snippets Manager (Super+Shift+S or Launcher "snippets").
// Manages auto-expanding triggers (e.g. !gmail -> email) backed by SnippetsState + snippets_daemon.py.
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: snipWin

    required property var shell
    required property var theme
    required property var snippetsState

    screen: shell.activeScreen
    visible: shell.activeOverlay === "snippets"

    anchors { top: true; bottom: true; left: true; right: true }

    color: "transparent"
    WlrLayershell.namespace: "darkrader-snippets"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property string query: ""
    property int selectedIndex: 0
    property bool editMode: false
    property string editingOldTrigger: ""
    property string formError: ""

    property bool dragged: false
    property bool dragActive: false
    property real cardX: 0
    property real cardY: 72
    property real dragGrabX: 0
    property real dragGrabY: 0

    Region { id: cardMask; item: snipCard }
    Region { id: fullMask; item: snipWin.contentItem }
    mask: Region { regions: !snipWin.visible ? [] : (snipWin.dragged && !snipWin.dragActive) ? [cardMask] : [fullMask] }

    onVisibleChanged: {
        if (visible) {
            snippetsState.reload();
            query = "";
            selectedIndex = 0;
            editMode = false;
            editingOldTrigger = "";
            formError = "";
            dragged = false;
            dragActive = false;
            searchInput.forceActiveFocus();
        }
    }

    readonly property var filtered: {
        const q = query.trim().toLowerCase();
        const list = snippetsState.snippets || [];
        if (!q) return list;
        return list.filter(s =>
            s.trigger.toLowerCase().includes(q) ||
            (s.name && s.name.toLowerCase().includes(q)) ||
            s.content.toLowerCase().includes(q)
        );
    }

    onFilteredChanged: {
        if (selectedIndex >= filtered.length) selectedIndex = Math.max(0, filtered.length - 1);
    }

    function nudgeCard(dx, dy) {
        if (!dragged) { cardX = snipCard.x; cardY = snipCard.y; }
        dragged = true;
        cardX = Math.max(12, Math.min(snipWin.width - snipCard.width - 12, cardX + dx));
        cardY = Math.max(12, Math.min(snipWin.height - snipCard.height - 12, cardY + dy));
    }

    function openCreateForm() {
        editingOldTrigger = "";
        triggerInput.text = "!";
        nameInput.text = "";
        contentInput.text = "";
        formError = "";
        editMode = true;
        triggerInput.forceActiveFocus();
        triggerInput.cursorPosition = triggerInput.text.length;
    }

    function openEditForm(item) {
        if (!item) return;
        editingOldTrigger = item.trigger;
        triggerInput.text = item.trigger;
        nameInput.text = item.name || "";
        contentInput.text = item.content || "";
        formError = "";
        editMode = true;
        triggerInput.forceActiveFocus();
        triggerInput.selectAll();
    }

    function cancelForm() {
        editMode = false;
        editingOldTrigger = "";
        formError = "";
        searchInput.forceActiveFocus();
    }

    function submitForm() {
        const trig = triggerInput.text.trim();
        const name = nameInput.text.trim();
        const content = contentInput.text;
        if (!trig) {
            formError = "Trigger is required (e.g. !gmail)";
            triggerInput.forceActiveFocus();
            return;
        }
        if (/\s/.test(trig)) {
            formError = "Trigger cannot contain spaces";
            triggerInput.forceActiveFocus();
            return;
        }
        if (!content) {
            formError = "Replacement text cannot be empty";
            contentInput.forceActiveFocus();
            return;
        }
        snippetsState.upsertSnippet(editingOldTrigger, trig, name, content);
        editMode = false;
        editingOldTrigger = "";
        formError = "";
        searchInput.forceActiveFocus();
    }

    function copySnippet(item) {
        if (!item) return;
        shell.closeOverlays();
        shell.copyText(item.content);
        shell.showToast("󰅌", "Copied " + item.trigger);
    }

    function insertSnippet(item) {
        if (!item) return;
        shell.closeOverlays();
        snippetsState.typeIntoFocusedWindow(item.content);
    }

    function deleteSelected() {
        const item = filtered[selectedIndex];
        if (!item) return;
        snippetsState.deleteSnippet(item.trigger);
    }

    Rectangle {
        anchors.fill: parent
        visible: !snipWin.dragged
        color: snipWin.theme.backdrop
        MouseArea {
            anchors.fill: parent
            onClicked: snipWin.shell.closeOverlays()
        }
    }

    GlassCard {
        id: snipCard
        theme: snipWin.theme
        highlighted: true
        width: Math.min(620, parent.width - 48)
        height: 500
        x: snipWin.dragged ? snipWin.cardX : Math.round((parent.width - width) / 2)
        y: snipWin.dragged ? snipWin.cardY : 72

        MouseArea {
            anchors.fill: parent
            cursorShape: snipWin.dragActive ? Qt.ClosedHandCursor : Qt.ArrowCursor
            onPressed: mouse => {
                const pt = mapToItem(snipWin.contentItem, mouse.x, mouse.y);
                if (!snipWin.dragged) { snipWin.cardX = snipCard.x; snipWin.cardY = snipCard.y; }
                snipWin.dragGrabX = pt.x - snipCard.x;
                snipWin.dragGrabY = pt.y - snipCard.y;
                snipWin.dragActive = true;
            }
            onPositionChanged: mouse => {
                if (!pressed) return;
                const pt = mapToItem(snipWin.contentItem, mouse.x, mouse.y);
                snipWin.dragged = true;
                snipWin.cardX = Math.max(12, Math.min(snipWin.width - snipCard.width - 12, pt.x - snipWin.dragGrabX));
                snipWin.cardY = Math.max(12, Math.min(snipWin.height - snipCard.height - 12, pt.y - snipWin.dragGrabY));
            }
            onReleased: snipWin.dragActive = false
            onDoubleClicked: { snipWin.dragged = false; snipWin.dragActive = false; }
        }

        Column {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            // Header
            Item {
                width: parent.width
                height: 30

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 9

                    Text {
                        text: "󰅍"
                        font.family: snipWin.theme.monoFamily
                        font.pixelSize: 16
                        color: snipWin.theme.accent
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: snipWin.editMode
                            ? (snipWin.editingOldTrigger ? "Edit Snippet" : "New Snippet")
                            : "Text Snippets"
                        font.family: snipWin.theme.fontFamily
                        font.pixelSize: snipWin.theme.titleSize
                        font.weight: Font.DemiBold
                        color: snipWin.theme.text
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    // Auto-expand toggle pill
                    Rectangle {
                        id: togglePill
                        visible: !snipWin.editMode
                        width: toggleRow.implicitWidth + 18
                        height: 26
                        radius: 13
                        color: snippetsState.enabled ? snipWin.theme.accentFill : snipWin.theme.buttonBg
                        border.width: 1
                        border.color: snippetsState.enabled ? snipWin.theme.accentBorder : snipWin.theme.rimBorder

                        Row {
                            id: toggleRow
                            anchors.centerIn: parent
                            spacing: 6
                            Rectangle {
                                width: 7; height: 7; radius: 4
                                anchors.verticalCenter: parent.verticalCenter
                                color: snippetsState.enabled ? snipWin.theme.green : snipWin.theme.muted
                            }
                            Text {
                                text: snippetsState.enabled ? "Auto-expand ON" : "Auto-expand OFF"
                                font.family: snipWin.theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: snippetsState.enabled ? snipWin.theme.accentInk : snipWin.theme.secondary
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: snippetsState.toggleEnabled()
                        }
                    }

                    // + New button
                    Rectangle {
                        visible: !snipWin.editMode
                        width: newLabel.implicitWidth + 18
                        height: 26
                        radius: 13
                        color: newMouse.containsMouse ? snipWin.theme.accentFillHover : snipWin.theme.accentFill
                        border.width: 1
                        border.color: snipWin.theme.accentBorder

                        Text {
                            id: newLabel
                            anchors.centerIn: parent
                            text: "+ New"
                            font.family: snipWin.theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: snipWin.theme.accentInk
                        }

                        MouseArea {
                            id: newMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: snipWin.openCreateForm()
                        }
                    }
                }
            }

            // ===================== LIST VIEW =====================
            Column {
                visible: !snipWin.editMode
                width: parent.width
                height: parent.height - 42
                spacing: 10

                // Search bar
                Rectangle {
                    width: parent.width
                    height: 40
                    radius: snipWin.theme.controlRadius
                    color: snipWin.theme.controlBg
                    border.width: 1
                    border.color: searchInput.activeFocus ? snipWin.theme.accentBorder : snipWin.theme.rimBorder

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        Text {
                            text: "󰍉"
                            font.family: snipWin.theme.monoFamily
                            font.pixelSize: 15
                            color: snipWin.theme.muted
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        TextInput {
                            id: searchInput
                            width: parent.width - 28
                            anchors.verticalCenter: parent.verticalCenter
                            color: snipWin.theme.text
                            selectionColor: snipWin.theme.accentFillHover
                            font.family: snipWin.theme.fontFamily
                            font.pixelSize: 14
                            clip: true
                            onTextChanged: {
                                snipWin.query = text;
                                snipWin.selectedIndex = 0;
                            }

                            Text {
                                visible: !searchInput.text
                                text: "Search snippets or triggers (!gmail, !phone)..."
                                color: snipWin.theme.muted
                                font.family: snipWin.theme.fontFamily
                                font.pixelSize: 13
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Keys.onPressed: event => {
                                const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
                                const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
                                const alt = (event.modifiers & Qt.AltModifier) !== 0;

                                if (event.key === Qt.Key_Escape) {
                                    if (searchInput.text) {
                                        searchInput.text = "";
                                    } else {
                                        snipWin.shell.closeOverlays();
                                    }
                                    event.accepted = true;
                                } else if (shift && (event.key === Qt.Key_Left || event.key === Qt.Key_Right || event.key === Qt.Key_Up || event.key === Qt.Key_Down)) {
                                    const step = 36;
                                    if (event.key === Qt.Key_Left) snipWin.nudgeCard(-step, 0);
                                    if (event.key === Qt.Key_Right) snipWin.nudgeCard(step, 0);
                                    if (event.key === Qt.Key_Up) snipWin.nudgeCard(0, -step);
                                    if (event.key === Qt.Key_Down) snipWin.nudgeCard(0, step);
                                    event.accepted = true;
                                } else if (alt && (event.key === Qt.Key_H || event.key === Qt.Key_J || event.key === Qt.Key_K || event.key === Qt.Key_L)) {
                                    const step = 36;
                                    if (event.key === Qt.Key_H) snipWin.nudgeCard(-step, 0);
                                    if (event.key === Qt.Key_L) snipWin.nudgeCard(step, 0);
                                    if (event.key === Qt.Key_K) snipWin.nudgeCard(0, -step);
                                    if (event.key === Qt.Key_J) snipWin.nudgeCard(0, step);
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_J)) {
                                    if (snipWin.filtered.length > 0) {
                                        snipWin.selectedIndex = Math.min(snipWin.filtered.length - 1, snipWin.selectedIndex + 1);
                                        snipList.positionViewAtIndex(snipWin.selectedIndex, ListView.Contain);
                                    }
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_K)) {
                                    if (snipWin.filtered.length > 0) {
                                        snipWin.selectedIndex = Math.max(0, snipWin.selectedIndex - 1);
                                        snipList.positionViewAtIndex(snipWin.selectedIndex, ListView.Contain);
                                    }
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    const item = snipWin.filtered[snipWin.selectedIndex];
                                    if (item) {
                                        if (shift) snipWin.insertSnippet(item);
                                        else snipWin.copySnippet(item);
                                    }
                                    event.accepted = true;
                                } else if (ctrl && event.key === Qt.Key_N) {
                                    snipWin.openCreateForm();
                                    event.accepted = true;
                                } else if (ctrl && event.key === Qt.Key_E) {
                                    snipWin.openEditForm(snipWin.filtered[snipWin.selectedIndex]);
                                    event.accepted = true;
                                } else if (ctrl && event.key === Qt.Key_D) {
                                    snipWin.deleteSelected();
                                    event.accepted = true;
                                } else if (ctrl && event.key === Qt.Key_T) {
                                    snippetsState.toggleEnabled();
                                    event.accepted = true;
                                }
                            }
                        }
                    }
                }

                // Snippets list
                ListView {
                    id: snipList
                    width: parent.width
                    height: parent.height - 76
                    clip: true
                    spacing: 6
                    model: snipWin.filtered

                    delegate: Rectangle {
                        required property var modelData
                        required property int index

                        width: snipList.width
                        height: 54
                        radius: snipWin.theme.itemRadius
                        color: index === snipWin.selectedIndex
                            ? snipWin.theme.selectedTop
                            : (rowMouse.containsMouse ? snipWin.theme.buttonBg : "transparent")
                        border.width: index === snipWin.selectedIndex ? 1 : 0
                        border.color: snipWin.theme.accentBorder

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: snipWin.selectedIndex = index
                            onClicked: mouse => {
                                if (mouse.modifiers & Qt.ShiftModifier) snipWin.insertSnippet(modelData);
                                else snipWin.copySnippet(modelData);
                            }
                        }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            spacing: 12

                            // Trigger pill
                            Rectangle {
                                width: Math.max(76, trigText.implicitWidth + 18)
                                height: 28
                                radius: 10
                                anchors.verticalCenter: parent.verticalCenter
                                color: snipWin.theme.accentFill
                                border.width: 1
                                border.color: snipWin.theme.accentBorder

                                Text {
                                    id: trigText
                                    anchors.centerIn: parent
                                    text: modelData.trigger
                                    font.family: snipWin.theme.monoFamily
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: snipWin.theme.accentInk
                                }
                            }

                            // Name + content preview
                            Column {
                                width: parent.width - Math.max(76, trigText.implicitWidth + 18) - 86
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: modelData.name || modelData.trigger
                                    font.family: snipWin.theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    color: snipWin.theme.text
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: modelData.content.replace(/\n/g, " ↵ ")
                                    font.family: snipWin.theme.monoFamily
                                    font.pixelSize: 11
                                    color: snipWin.theme.secondary
                                    elide: Text.ElideRight
                                }
                            }

                            // Edit & delete icon buttons
                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6

                                Rectangle {
                                    width: 26; height: 26; radius: 8
                                    color: editBtnMouse.containsMouse ? snipWin.theme.buttonHover : snipWin.theme.buttonBg
                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰏫"
                                        font.family: snipWin.theme.monoFamily
                                        font.pixelSize: 12
                                        color: snipWin.theme.secondary
                                    }
                                    MouseArea {
                                        id: editBtnMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: snipWin.openEditForm(modelData)
                                    }
                                }

                                Rectangle {
                                    width: 26; height: 26; radius: 8
                                    color: delBtnMouse.containsMouse ? snipWin.theme.powerFillHover : snipWin.theme.buttonBg
                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰆴"
                                        font.family: snipWin.theme.monoFamily
                                        font.pixelSize: 12
                                        color: delBtnMouse.containsMouse ? snipWin.theme.red : snipWin.theme.secondary
                                    }
                                    MouseArea {
                                        id: delBtnMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: snippetsState.deleteSnippet(modelData.trigger)
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        visible: snipWin.filtered.length === 0
                        anchors.centerIn: parent
                        text: snipWin.query ? "No snippets match \"" + snipWin.query + "\"" : "No snippets yet — press Ctrl+N to create one"
                        font.family: snipWin.theme.fontFamily
                        font.pixelSize: 13
                        color: snipWin.theme.muted
                    }
                }

                // Footer keyboard hints
                Text {
                    width: parent.width
                    text: "Enter copy · Shift+Enter type · Ctrl+N new · Ctrl+E edit · Ctrl+D delete · Ctrl+T toggle"
                    font.family: snipWin.theme.fontFamily
                    font.pixelSize: 11
                    color: snipWin.theme.muted
                    elide: Text.ElideRight
                }
            }

            // ===================== CREATE / EDIT FORM =====================
            Column {
                visible: snipWin.editMode
                width: parent.width
                height: parent.height - 42
                spacing: 12

                // Trigger field
                Column {
                    width: parent.width
                    spacing: 5
                    Text {
                        text: "TRIGGER KEYWORD (auto-expands as you type anywhere)"
                        font.family: snipWin.theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        color: snipWin.theme.muted
                    }
                    Rectangle {
                        width: parent.width
                        height: 38
                        radius: snipWin.theme.controlRadius
                        color: snipWin.theme.controlBg
                        border.width: 1
                        border.color: triggerInput.activeFocus ? snipWin.theme.accentBorder : snipWin.theme.rimBorder

                        TextInput {
                            id: triggerInput
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            color: snipWin.theme.accentInk
                            selectionColor: snipWin.theme.accentFillHover
                            font.family: snipWin.theme.monoFamily
                            font.pixelSize: 13
                            clip: true
                            KeyNavigation.tab: nameInput
                            KeyNavigation.backtab: cancelBtn
                            Keys.onEscapePressed: snipWin.cancelForm()
                            Keys.onReturnPressed: event => {
                                if (event.modifiers & Qt.ControlModifier) snipWin.submitForm();
                                else nameInput.forceActiveFocus();
                            }
                        }
                    }
                }

                // Name field
                Column {
                    width: parent.width
                    spacing: 5
                    Text {
                        text: "LABEL (optional)"
                        font.family: snipWin.theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        color: snipWin.theme.muted
                    }
                    Rectangle {
                        width: parent.width
                        height: 38
                        radius: snipWin.theme.controlRadius
                        color: snipWin.theme.controlBg
                        border.width: 1
                        border.color: nameInput.activeFocus ? snipWin.theme.accentBorder : snipWin.theme.rimBorder

                        TextInput {
                            id: nameInput
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            color: snipWin.theme.text
                            selectionColor: snipWin.theme.accentFillHover
                            font.family: snipWin.theme.fontFamily
                            font.pixelSize: 13
                            clip: true
                            KeyNavigation.tab: contentInput
                            KeyNavigation.backtab: triggerInput
                            Keys.onEscapePressed: snipWin.cancelForm()
                            Keys.onReturnPressed: event => {
                                if (event.modifiers & Qt.ControlModifier) snipWin.submitForm();
                                else contentInput.forceActiveFocus();
                            }
                            Text {
                                visible: !nameInput.text
                                text: "e.g. Personal Gmail"
                                color: snipWin.theme.muted
                                font.family: snipWin.theme.fontFamily
                                font.pixelSize: 12
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }
                }

                // Replacement content field
                Column {
                    width: parent.width
                    spacing: 5
                    Text {
                        text: "REPLACEMENT TEXT"
                        font.family: snipWin.theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        color: snipWin.theme.muted
                    }
                    Rectangle {
                        width: parent.width
                        height: 150
                        radius: snipWin.theme.controlRadius
                        color: snipWin.theme.controlBg
                        border.width: 1
                        border.color: contentInput.activeFocus ? snipWin.theme.accentBorder : snipWin.theme.rimBorder

                        Flickable {
                            anchors.fill: parent
                            anchors.margins: 10
                            contentWidth: width
                            contentHeight: Math.max(height, contentInput.implicitHeight)
                            clip: true

                            TextEdit {
                                id: contentInput
                                width: parent.width
                                height: Math.max(parent.height, implicitHeight)
                                color: snipWin.theme.text
                                selectionColor: snipWin.theme.accentFillHover
                                font.family: snipWin.theme.monoFamily
                                font.pixelSize: 13
                                wrapMode: TextEdit.Wrap
                                Keys.onPressed: event => {
                                    const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
                                    const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
                                    if (event.key === Qt.Key_Escape) {
                                        snipWin.cancelForm();
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Tab && !ctrl) {
                                        if (shift) nameInput.forceActiveFocus();
                                        else saveBtn.forceActiveFocus();
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Backtab) {
                                        nameInput.forceActiveFocus();
                                        event.accepted = true;
                                    } else if (ctrl && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                                        snipWin.submitForm();
                                        event.accepted = true;
                                    }
                                }
                            }
                        }
                    }
                }

                Text {
                    visible: snipWin.formError.length > 0
                    text: snipWin.formError
                    font.family: snipWin.theme.fontFamily
                    font.pixelSize: 12
                    color: snipWin.theme.red
                }

                // Form actions
                Item {
                    width: parent.width
                    height: 36

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Tab next field · Ctrl+Enter save · Esc cancel"
                        font.family: snipWin.theme.fontFamily
                        font.pixelSize: 11
                        color: snipWin.theme.muted
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Rectangle {
                            id: cancelBtn
                            width: 84; height: 32; radius: 12
                            focus: false
                            activeFocusOnTab: true
                            color: (cancelMouse.containsMouse || activeFocus) ? snipWin.theme.buttonHover : snipWin.theme.buttonBg
                            border.width: 1
                            border.color: activeFocus ? snipWin.theme.accentBorder : snipWin.theme.rimBorder

                            Text {
                                anchors.centerIn: parent
                                text: "Cancel"
                                font.family: snipWin.theme.fontFamily
                                font.pixelSize: 12
                                color: snipWin.theme.secondary
                            }

                            KeyNavigation.tab: triggerInput
                            KeyNavigation.backtab: saveBtn
                            Keys.onReturnPressed: snipWin.cancelForm()
                            Keys.onSpacePressed: snipWin.cancelForm()
                            Keys.onEscapePressed: snipWin.cancelForm()

                            MouseArea {
                                id: cancelMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: snipWin.cancelForm()
                            }
                        }

                        Rectangle {
                            id: saveBtn
                            width: 96; height: 32; radius: 12
                            focus: false
                            activeFocusOnTab: true
                            color: (saveMouse.containsMouse || activeFocus) ? snipWin.theme.accentFillHover : snipWin.theme.accentFill
                            border.width: 1
                            border.color: snipWin.theme.accentBorder

                            Text {
                                anchors.centerIn: parent
                                text: "Save"
                                font.family: snipWin.theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: snipWin.theme.accentInk
                            }

                            KeyNavigation.tab: cancelBtn
                            KeyNavigation.backtab: contentInput
                            Keys.onReturnPressed: snipWin.submitForm()
                            Keys.onSpacePressed: snipWin.submitForm()
                            Keys.onEscapePressed: snipWin.cancelForm()

                            MouseArea {
                                id: saveMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: snipWin.submitForm()
                            }
                        }
                    }
                }
            }
        }
    }
}
