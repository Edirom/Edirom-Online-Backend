xquery version "3.1";
(:
 : For LICENSE-Details please refer to the LICENSE file in the root directory of this repository.
 :)

(:~
 : This module provides library functions for Concordances.
 : It covers the groups and connections of a concordance, the filtering of concordances,
 : groups and connections by @xml:lang, and the shared IDs of language variants of a
 : connection (@sameAs).
 :)
module namespace concordance = "http://www.edirom.de/xquery/concordance";

(: IMPORTS ================================================================= :)

import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "eutil.xqm";

(: NAMESPACE DECLARATIONS ================================================== :)

declare namespace edirom = "http://www.edirom.de/ns/1.3";

(: FUNCTION DECLARATIONS =================================================== :)

(:~
 : Returns the ID of an element: its @xml:id if present, otherwise a generated ID
 :
 : @param $element The element to identify
 : @return The ID
 :)
declare function concordance:getId($element as element()) as xs:string {

    let $id := $element/string(@xml:id)
    return
        if (normalize-space($id) != '') then
            $id
        else
            generate-id($element)
};

(:~
 : Returns the connection referenced by the @sameAs of a connection (e.g. sameAs="#c1"),
 : independent of the @xml:lang of the referenced connection
 :
 : @param $connection The referencing connection
 : @return The referenced connection, or the empty sequence if @sameAs is missing or does not
 : resolve to a connection in the same document
 :)
declare function concordance:getSameAsTarget($connection as element(edirom:connection)) as element(edirom:connection)? {

    let $targetId := substring-after($connection/@sameAs, '#')
    return
        $connection/root()/id($targetId)[self::edirom:connection][1]
};

(:~
 : Returns the ID of a connection. Connections with @sameAs use the ID of the referenced
 : connection, so that all language variants of a connection share one ID.
 :
 : @param $connection The connection to identify
 : @return The ID
 :)
declare function concordance:getConnectionId($connection as element(edirom:connection)) as xs:string {

    concordance:getId((concordance:getSameAsTarget($connection), $connection)[1])
};

(:~
 : Returns the localized label of an edirom:groups or edirom:connections element, taken from
 : its edirom:names. Without edirom:names the label is empty, so that the names of descendant
 : groups or connections do not end up in the label.
 :
 : @param $element The edirom:groups or edirom:connections element
 : @param $lang The requested language
 : @return The label, or the empty string if there is no edirom:names element
 :)
declare function concordance:getLabel($element as element(), $lang as xs:string) as xs:string {

    if ($element/edirom:names) then
        eutil:getLocalizedName($element, $lang)
    else
        ''
};

(:~
 : Returns the groups of a concordance
 :
 : @param $parent The element containing the edirom:groups element
 : @param $lang The requested language
 : @return A map object with the keys "label" and "groups", or the empty sequence if there is
 : no edirom:groups element
 :)
declare function concordance:getGroups($parent as element(), $lang as xs:string) as map(*)? {

    if ($parent/edirom:groups) then (
        map {
            'label': concordance:getLabel($parent/edirom:groups, $lang),
            'groups': concordance:getSingleGroups($parent/edirom:groups, $lang)
        }
    ) else
        ()
};

(:~
 : Returns the individual groups, leaving out those of other languages
 :
 : @param $parent The edirom:groups element
 : @param $lang The requested language
 : @return An array of map objects with the keys "id", "name" and "connections"
 :)
declare function concordance:getSingleGroups($parent as element(edirom:groups), $lang as xs:string) as array(*) {

    array {
        for $group in $parent/edirom:group[not(@xml:lang) or @xml:lang = $lang]
        return
            map {
                'id': concordance:getId($group),
                'name': eutil:getLocalizedName($group, $lang),
                'connections': concordance:getConnections($group, $lang)
            }
    }
};

(:~
 : Returns the connections of a concordance or group
 :
 : @param $parent The element containing the edirom:connections element
 : @param $lang The requested language
 : @return A map object with the keys "label" and "connections", or the empty sequence if there
 : is no edirom:connections element
 :)
declare function concordance:getConnections($parent as element(), $lang as xs:string) as map(*)? {

    if ($parent/edirom:connections) then (
        map {
            'label': concordance:getLabel($parent/edirom:connections, $lang),
            'connections': concordance:getSingleConnections($parent/edirom:connections, $lang)
        }
    ) else
        ()
};

(:~
 : Returns the individual connections, leaving out those of other languages
 :
 : @param $parent The edirom:connections element
 : @param $lang The requested language
 : @return An array of map objects with the keys "id", "name" and "plist"
 :)
declare function concordance:getSingleConnections($parent as element(edirom:connections), $lang as xs:string) as array(*) {

    array {
        for $connection in $parent/edirom:connection[not(@xml:lang) or @xml:lang = $lang]
        return
            map {
                'id': concordance:getConnectionId($connection),
                'name': $connection/string(@name),
                'plist': $connection/string(@plist)
            }
    }
};

(:~
 : Returns the concordances of a work, leaving out those of other languages
 :
 : @param $work The work element containing the concordances, may be empty
 : @param $lang The requested language
 : @return An array of map objects with the keys "id", "name", "groups" and "connections"
 :)
declare function concordance:getConcordances($work as element()?, $lang as xs:string) as array(*) {

    array {
        for $concordance in $work//edirom:concordance[not(@xml:lang) or @xml:lang = $lang]
        return
            map {
                'id': concordance:getId($concordance),
                'name': eutil:getLocalizedName($concordance, $lang),
                'groups': concordance:getGroups($concordance, $lang),
                'connections': concordance:getConnections($concordance, $lang)
            }
    }
};
