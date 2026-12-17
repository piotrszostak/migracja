-- Zdarzenia KDE dla testu zbierania faktów (tryb WAL sprawdza tests/kde.bats).
CREATE TABLE ResourceEvent (usedActivity TEXT, initiatingAgent TEXT, targettedResource TEXT, start INTEGER, end INTEGER );
CREATE TABLE ResourceScoreCache (usedActivity TEXT, initiatingAgent TEXT, targettedResource TEXT, scoreType INTEGER, cachedScore FLOAT, firstUpdate INTEGER, lastUpdate INTEGER, PRIMARY KEY(usedActivity, initiatingAgent, targettedResource));
INSERT INTO ResourceEvent VALUES
 ('akt', 'org.kde.krunner', 'applications:floorp.desktop', 1787000100, 1787000100),
 ('akt', 'org.kde.plasmashell', 'applications:floorp.desktop', 1787000200, 1787000200),
 ('akt', 'org.kde.krunner', 'applications:floorp.desktop', 1787000300, 1787000300),
 ('akt', 'org.kde.gwenview', '/home/ja/a.jpg', 1787000400, 1787000400),
 ('akt', 'org.kde.gwenview', '/home/ja/b.jpg', 1787000500, 1787000500),
 ('akt', 'gwenview', '/home/ja/c.jpg', 1787000600, 1787000600),
 ('akt', '/usr/lib/xdg-desktop-portal-kde', '/home/ja/d.txt', 1785000000, 1785000000),
 ('akt', 'org.kde.plasmashell', 'applications:WebApp-poczta.desktop', 1787000700, 1787000700),
 ('akt', 'org.kde.plasmashell', 'applications:WebApp-poczta.desktop', 1787000800, 1787000800);
