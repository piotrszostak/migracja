-- Zdarzenia dopisane po checkpoincie: w kopii zostają tylko w pliku database-wal.
INSERT INTO ResourceEvent VALUES
 ('akt', 'gwenview', '/home/ja/a.jpg', 1787000500, 1787000500),
 ('akt', 'gwenview', '/home/ja/b.jpg', 1787000600, 1787000600),
 ('akt', 'org.kde.gwenview', '/home/ja/c.jpg', 1787000700, 1787000700),
 ('akt', '/usr/lib/xdg-desktop-portal-kde', '/home/ja/d.pdf', 1787000800, 1787000800),
 ('akt', '/usr/lib/xdg-desktop-portal-kde', 'file:///home/ja/e.pdf', 1787000900, 1787000900),
 ('akt', 'edytor', '/home/ja/notatka.txt', 1787001000, 1787001000),
 ('akt', 'org.kde.krunner', 'applications:floorp.desktop', 1787001100, 1787001100);
