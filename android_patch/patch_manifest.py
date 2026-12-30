import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()
mimes = [
    'application/pdf',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'text/plain',
]
data = ''.join('<data android:mimeType="%s"/>' % m for m in mimes)
cat = '<category android:name="android.intent.category.DEFAULT"/>'
view = (
    '<intent-filter>'
    '<action android:name="android.intent.action.VIEW"/>'
    + cat
    + '<category android:name="android.intent.category.BROWSABLE"/>'
    + '<data android:scheme="content"/><data android:scheme="file"/>'
    + data
    + '</intent-filter>'
)
send = (
    '<intent-filter>'
    '<action android:name="android.intent.action.SEND"/>'
    + cat
    + data
    + '</intent-filter>'
)
s = s.replace('</activity>', view + send + '</activity>', 1)
widget = (
    '<receiver android:name=".NoteWidget" android:exported="false" android:label="Hızlı Not">'
    '<intent-filter><action android:name="android.appwidget.action.APPWIDGET_UPDATE"/></intent-filter>'
    '<meta-data android:name="android.appwidget.provider" android:resource="@xml/note_widget_info"/>'
    '</receiver>'
)
s = s.replace('</application>', widget + '</application>', 1)
open(p, 'w', encoding='utf-8').write(s)
