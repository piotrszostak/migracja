-- Część bazy przeniesiona do pliku database (przed checkpointem).
CREATE TABLE SchemaInfo (key text PRIMARY KEY, value text);
CREATE TABLE ResourceEvent (usedActivity TEXT, initiatingAgent TEXT, targettedResource TEXT, start INTEGER, end INTEGER );
CREATE TABLE ResourceScoreCache (usedActivity TEXT, initiatingAgent TEXT, targettedResource TEXT, scoreType INTEGER, cachedScore FLOAT, firstUpdate INTEGER, lastUpdate INTEGER, PRIMARY KEY(usedActivity, initiatingAgent, targettedResource));
INSERT INTO ResourceEvent VALUES
 ('akt', 'org.kde.krunner', 'applications:floorp.desktop', 1787000100, 1787000100),
 ('akt', 'org.kde.plasmashell', 'applications:floorp.desktop', 1787000200, 1787000200),
 ('akt', 'org.kde.libtaskmanager', 'applications:org.kde.dolphin.desktop', 1787000300, 1787000300),
 ('akt', 'org.kde.dolphin', '/home/ja/dokument.txt', 1787000400, 1787000400);
INSERT INTO ResourceScoreCache VALUES
 ('akt', 'org.kde.krunner', 'applications:floorp.desktop', 0, 2.5, 1787000100, 1787001100),
 ('akt', 'org.kde.krunner', 'applications:org.kde.okular.desktop', 0, 0.7, 1780000000, 1780000000),
 ('akt', 'org.kde.libtaskmanager', 'applications:org.kde.okular.desktop', 0, 0.3, 1780000000, 1780000000),
 ('akt', 'org.kde.krunner', 'applications:stary.desktop', 0, 0.0, 1770000000, 1770000000);
