class_name BrowserDialog
extends RefCounted

## The native dialog (`alert`, `confirm`, `prompt`) the page is blocked on, named after the
## `BrowserDialog` interface of the browser server, like [BrowserResult].
##
## A dialog freezes the whole page, so while one is open the reply carries no fresh title and no
## screenshot, and only [constant BrowserStep.ACTION_DIALOG] runs until it is answered.

var type: String = StringUtils.EMPTY
var message: String = StringUtils.EMPTY
