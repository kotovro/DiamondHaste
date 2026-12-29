class_name FakeAuthority
extends Authority
## Подмена Authority для тестов: роль хоста задаётся полем hosting.

var hosting := true


func is_host(_node: Node) -> bool:
	return hosting
