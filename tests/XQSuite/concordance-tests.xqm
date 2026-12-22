xquery version "3.1";

(:~
 : XQSuite tests for the concordance functions in data/xqm/concordance.xqm.
 :)
module namespace cct = "http://www.edirom.de/xquery/xqsuite/concordance-tests";

import module namespace concordance = "http://www.edirom.de/xquery/concordance" at "xmldb:exist:///db/apps/Edirom-Online-Backend/data/xqm/concordance.xqm";

declare namespace edirom = "http://www.edirom.de/ns/1.3";
declare namespace test = "http://exist-db.org/xquery/xqsuite";

(: The fixture is addressed by path rather than held as a document, because id() only
 : works on stored documents, not on constructed nodes. :)
declare variable $cct:fixture := "xmldb:exist:///db/apps/Edirom-Online-Backend/tests/XQSuite/data/concordances-lang.xml";

(: HELPERS ================================================================= :)

declare %private function cct:element($id as xs:string) as element()? {
    doc($cct:fixture)/id($id)
};

declare %private function cct:connection($name as xs:string) as element(edirom:connection) {
    doc($cct:fixture)//edirom:connection[@name = $name]
};

(: concordance:getId ======================================================= :)

declare
    (: an existing @xml:id is used as it is :)
    %test:args("<connection xmlns='http://www.edirom.de/ns/1.3' xml:id='c1'/>") %test:assertEquals("c1")
    function cct:test-getId($element as element()) as xs:string {
        concordance:getId($element)
};

declare
    (: elements without @xml:id get distinct, non-empty IDs :)
    %test:assertTrue
    function cct:test-getId-generated() as xs:boolean {
        let $elements := <connections xmlns="http://www.edirom.de/ns/1.3"><connection/><connection/></connections>
        let $ids := $elements/edirom:connection ! concordance:getId(.)
        return
            count(distinct-values($ids[. ne ''])) eq 2
};

(: concordance:getSameAsTarget ============================================= :)

declare
    (: the referenced connection is found in a group of another language :)
    %test:args("Page 1")        %test:assertEquals("p1")
    (: the referenced connection may itself be tagged with another language :)
    %test:args("English")       %test:assertEquals("c-de")
    (: there is no target without @sameAs :)
    %test:args("untagged")      %test:assertEquals("")
    (: an unknown ID does not resolve :)
    %test:args("dangling")      %test:assertEquals("")
    (: the "#" is required :)
    %test:args("no hash")       %test:assertEquals("")
    (: only connections can be referenced :)
    %test:args("wrong type")    %test:assertEquals("")
    function cct:test-getSameAsTarget($name as xs:string) as xs:string {
        string(concordance:getSameAsTarget(cct:connection($name))/@xml:id)
};

(: concordance:getConnectionId ============================================= :)

declare
    (: without @sameAs the connection keeps its own ID :)
    %test:args("Seite 1")       %test:assertEquals("p1")
    (: a referencing connection takes the ID of its target :)
    %test:args("Page 1")        %test:assertEquals("p1")
    (: the ID of the target wins over the own ID :)
    %test:args("Page 2")        %test:assertEquals("p2")
    (: an invalid reference is ignored :)
    %test:args("dangling")      %test:assertEquals("c-dangling")
    %test:args("no hash")       %test:assertEquals("c-no-hash")
    %test:args("wrong type")    %test:assertEquals("c-wrong-type")
    function cct:test-getConnectionId($name as xs:string) as xs:string {
        concordance:getConnectionId(cct:connection($name))
};

(: concordance:getGroups =================================================== :)

declare
    (: the label is localized :)
    %test:args("de") %test:assertEquals("Fassung")
    %test:args("en") %test:assertEquals("Version")
    function cct:test-getGroups-label($lang as xs:string) as xs:string? {
        concordance:getGroups(cct:element("conc-groups"), $lang)?label
};

declare
    (: without edirom:names the label is empty and does not contain the names of the groups :)
    %test:args("de") %test:assertEquals("")
    %test:args("en") %test:assertEquals("")
    function cct:test-getGroups-label-without-names($lang as xs:string) as xs:string? {
        concordance:getGroups(cct:element("conc-without-labels"), $lang)?label
};

declare
    (: there is no result for a concordance without edirom:groups :)
    %test:assertEmpty
    function cct:test-getGroups-without-groups() as map(*)? {
        concordance:getGroups(cct:element("conc-connections"), "en")
};

(: concordance:getSingleGroups ============================================= :)

declare
    (: untagged groups are always returned, tagged ones only for their language :)
    %test:args("de") %test:assertEquals("grp-de grp-all")
    %test:args("en") %test:assertEquals("grp-en grp-all")
    function cct:test-getSingleGroups-filter($lang as xs:string) as xs:string {
        string-join(concordance:getSingleGroups(cct:element("conc-groups")/edirom:groups, $lang)?*?id, " ")
};

declare
    (: the group names are localized :)
    %test:args("de") %test:assertEquals("Deutsch Alle")
    %test:args("en") %test:assertEquals("English All")
    function cct:test-getSingleGroups-name($lang as xs:string) as xs:string {
        string-join(concordance:getSingleGroups(cct:element("conc-groups")/edirom:groups, $lang)?*?name, " ")
};

(: concordance:getConnections ============================================== :)

declare
    (: the label is localized :)
    %test:args("de") %test:assertEquals("Takt")
    %test:args("en") %test:assertEquals("Bar")
    function cct:test-getConnections-label($lang as xs:string) as xs:string? {
        concordance:getConnections(cct:element("grp-all"), $lang)?label
};

declare
    (: without edirom:names the label is empty :)
    %test:args("de") %test:assertEquals("")
    %test:args("en") %test:assertEquals("")
    function cct:test-getConnections-label-without-names($lang as xs:string) as xs:string? {
        concordance:getConnections(cct:element("grp-without-label"), $lang)?label
};

declare
    (: there is no result for a concordance without edirom:connections :)
    %test:assertEmpty
    function cct:test-getConnections-without-connections() as map(*)? {
        concordance:getConnections(cct:element("conc-groups"), "de")
};

(: concordance:getSingleConnections ======================================== :)

declare
    (: untagged connections are always returned, tagged ones only for their language :)
    %test:args("de") %test:assertEquals("German|untagged|dangling|no hash|wrong type")
    %test:args("en") %test:assertEquals("English|untagged|dangling|no hash|wrong type")
    function cct:test-getSingleConnections-filter($lang as xs:string) as xs:string {
        string-join(concordance:getSingleConnections(cct:element("grp-all")/edirom:connections, $lang)?*?name, "|")
};

(: concordance:getConcordances ============================================= :)

declare
    (: untagged concordances are always returned, tagged ones only for their language :)
    %test:args("de") %test:assertEquals("conc-groups conc-de conc-connections")
    %test:args("en") %test:assertEquals("conc-groups conc-en conc-connections")
    function cct:test-getConcordances-filter($lang as xs:string) as xs:string {
        string-join(concordance:getConcordances(cct:element("test-work"), $lang)?*?id, " ")
};

declare
    (: the concordance names are localized :)
    %test:args("de") %test:assertEquals("Bandkonkordanz|Nur deutsch|Ohne Gruppen")
    %test:args("en") %test:assertEquals("Book Concordance|English only|Without groups")
    function cct:test-getConcordances-name($lang as xs:string) as xs:string {
        string-join(concordance:getConcordances(cct:element("test-work"), $lang)?*?name, "|")
};

declare
    (: both language variants expose the same connection IDs :)
    %test:args("de", "grp-de") %test:assertEquals("p1 p2")
    %test:args("en", "grp-en") %test:assertEquals("p1 p2")
    function cct:test-getConcordances-connection-ids($lang as xs:string, $groupId as xs:string) as xs:string {
        let $concordances := concordance:getConcordances(cct:element("test-work"), $lang)
        let $group := $concordances?*?groups?groups?*[?id = $groupId]
        return
            string-join($group?connections?connections?*?id, " ")
};

declare
    (: only the ID is taken from the referenced connection, name and plist are not :)
    %test:args("de", "grp-de") %test:assertEquals("Seite 1: abcd|Seite 2: efgh")
    %test:args("en", "grp-en") %test:assertEquals("Page 1: ABCD|Page 2: EFGH")
    function cct:test-getConcordances-connection-content($lang as xs:string, $groupId as xs:string) as xs:string {
        let $concordances := concordance:getConcordances(cct:element("test-work"), $lang)
        let $group := $concordances?*?groups?groups?*[?id = $groupId]
        return
            string-join($group?connections?connections?* ! (?name || ": " || ?plist), "|")
};

declare
    (: connections can belong to a concordance directly, without any group :)
    %test:assertEquals("d1")
    function cct:test-getConcordances-without-groups() as xs:string {
        let $concordance := concordance:getConcordances(cct:element("test-work"), "en")?*[?id = "conc-connections"]
        return
            string-join(($concordance?groups?groups?*?id, $concordance?connections?connections?*?id), " ")
};

declare
    (: a work without concordances yields an empty array :)
    %test:args("test-work-without-concordances") %test:assertEquals(0)
    (: so does an unknown work :)
    %test:args("no-such-work") %test:assertEquals(0)
    function cct:test-getConcordances-empty($workId as xs:string) as xs:integer {
        array:size(concordance:getConcordances(cct:element($workId), "en"))
};
