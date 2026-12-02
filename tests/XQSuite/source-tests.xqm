xquery version "3.1";

module namespace st = "http://www.edirom.de/xquery/xqsuite/source-tests";

import module namespace source = "http://www.edirom.de/xquery/source" at "xmldb:exist:///db/apps/Edirom-Online-Backend/data/xqm/source.xqm";
import module namespace eutil = "http://www.edirom.de/xquery/eutil" at "xmldb:exist:///db/apps/Edirom-Online-Backend/data/xqm/eutil.xqm";

declare namespace mei="http://www.music-encoding.org/ns/mei";
declare namespace test="http://exist-db.org/xquery/xqsuite";

(: The fixture is addressed by path rather than held as a document, because id() only
 : works on stored documents, not on constructed nodes. :)
declare variable $st:parts-labelled := "xmldb:exist:///db/apps/Edirom-Online-Backend/tests/XQSuite/data/mei-parts-labelled.xml";
declare variable $st:facsimile := "xmldb:exist:///db/apps/Edirom-Online-Backend/tests/XQSuite/data/mei-facsimile.xml";


(: source:label-or-n ======================================================== :)

declare
    (: @label wins over @n :)
    %test:args("measure_3f9a1c2d-flauto-one")   %test:assertEquals("1")
    (: an alphanumeric @label survives verbatim :)
    %test:args("measure_5b7e4d8a-flauto-two")   %test:assertEquals("2b")
    (: @n is used only where there is no @label :)
    %test:args("measure_7d3b5e0f-score-one")    %test:assertEquals("1")
    function st:test-label-or-n($measureId as xs:string) as xs:string? {
        source:label-or-n(doc($st:parts-labelled)/id($measureId))
};

(: source:getSurfaceTitle =================================================== :)

declare
    (: @label takes precedence over @n :)
    %test:args("<surface xmlns='http://www.music-encoding.org/ns/mei' label='recto' n='1'/>") %test:assertEquals("recto")
    (: @n is used when @label is absent :)
    %test:args("<surface xmlns='http://www.music-encoding.org/ns/mei' n='2'/>") %test:assertEquals("2")
    function st:test-getSurfaceTitle($surface as element()) as xs:string? {
        source:getSurfaceTitle($surface)
};

(: source:getZoneIdsFromMeasure ============================================= :)

declare
    (: the leading fragment marker is removed :)
    %test:args("<measure xmlns='http://www.music-encoding.org/ns/mei' facs='#zone_bar-2001'/>") %test:assertEquals("zone_bar-2001")
    (: a bare zone ID is preserved :)
    %test:args("<measure xmlns='http://www.music-encoding.org/ns/mei' facs='zone_bar-2001'/>") %test:assertEquals("zone_bar-2001")
    (: multiple references are returned in facs order :)
    %test:args("<measure xmlns='http://www.music-encoding.org/ns/mei' facs='#zone_bar-2001 #zone_bar-2002'/>") %test:assertEquals("zone_bar-2001|zone_bar-2002")
    (: missing references return an empty sequence :)
    %test:args("<measure xmlns='http://www.music-encoding.org/ns/mei'/>") %test:assertEquals("")
    (: an absent measure also returns an empty sequence :)
    %test:arg("measure") %test:assertEquals("")
    function st:test-getZoneIdsFromMeasure($measure as element(mei:measure)?) as xs:string {
        string-join(source:getZoneIdsFromMeasure($measure), "|")
};

(: source:getSurfaceForZone ================================================= :)

declare
    (: a zone resolves to the surface that contains it :)
    %test:arg("zoneId", "zone_bar-2001") %test:assertEquals("facsimile-2001002")
    (: an unknown zone does not resolve to a surface :)
    %test:arg("zoneId", "no-such-zone") %test:assertEquals("")
    function st:test-getSurfaceForZone($zoneId as xs:string) as xs:string {
        string(source:getSurfaceForZone(eutil:getDoc($st:facsimile), $zoneId)/@xml:id)
};


(: source:get-virtual-measure-id ============================================ :)

declare
    (: the mdiv @xml:id contains underscores and must survive intact :)
    %test:args("measure_3f9a1c2d-flauto-one")   %test:assertEquals("measure_test_mdiv_01_1")
    %test:args("measure_1e4a9b7c-oboe-two")     %test:assertEquals("measure_test_mdiv_01_2b")
    (: built from @n where there is no @label :)
    %test:args("measure_7d3b5e0f-score-one")    %test:assertEquals("measure_test_mdiv_02_1")
    function st:test-get-virtual-measure-id($measureId as xs:string) as xs:string {
        source:get-virtual-measure-id(doc($st:parts-labelled)/id($measureId))
};


(: source:measure-designations ============================================== :)

declare
    (: an ordinary measure accounts for itself only :)
    %test:args("measure_3f9a1c2d-flauto-one")      %test:assertEquals("1")
    (: nothing numeric to expand from, so returned unchanged :)
    %test:args("measure_5b7e4d8a-flauto-two")      %test:assertEquals("2b")
    (: a multiRest stands for @num measures, starting at its own designation :)
    %test:args("measure_d8b3a95c-rest")            %test:assertEquals("2,3,4")
    (: an explicit range label is expanded to the numbers it covers :)
    %test:args("measure_0c4e7a9b-range")           %test:assertEquals("1,2,3")
    (: the expanded form of an abbreviation accounts for itself, not for the run :)
    %test:args("measure_3e9a4d1b-expan-one")       %test:assertEquals("1")
    (: fallback to @n where there is no @label :)
    %test:args("measure_7d3b5e0f-score-one")       %test:assertEquals("1")
    function st:test-measure-designations($measureId as xs:string) as xs:string {
        string-join(source:measure-designations(doc($st:parts-labelled)/id($measureId)), ',')
};


(: source:effective-measures ================================================ :)

declare
    (: both forms present: only the three measures under mei:expan are in play :)
    %test:args("test_mdiv_05")
    %test:assertEquals("measure_3e9a4d1b-expan-one measure_7c2f5e8a-expan-two measure_1b6d9f3c-expan-three")
    (: no abbreviation involved, so every measure is in play :)
    %test:args("test_mdiv_02")   %test:assertEquals("measure_7d3b5e0f-score-one")
    function st:test-effective-measures($mdivId as xs:string) as xs:string {
        string-join(
            source:effective-measures(doc($st:parts-labelled)/id($mdivId))/string(@xml:id),
            ' ')
};


(: source:measure-reference ================================================= :)

declare
    (: one measure per part carries the designation, so they are addressed collectively :)
    %test:args("test_mdiv_01", "1")   %test:assertEquals("measure_test_mdiv_01_1")
    (: a single measure carrying the designation is addressed by its own @xml:id, and every
       number of a range resolves to that same measure so the display stays on its zone :)
    %test:args("test_mdiv_04", "1")   %test:assertEquals("measure_0c4e7a9b-range")
    %test:args("test_mdiv_04", "3")   %test:assertEquals("measure_0c4e7a9b-range")
    (: a measure with no @xml:id falls back to the virtual ID rather than an empty reference :)
    %test:args("test_mdiv_04", "4")   %test:assertEquals("measure_test_mdiv_04_4")
    (: the rest measure joins the parts that write the measures out :)
    %test:args("test_mdiv_03", "3")   %test:assertEquals("measure_test_mdiv_03_3")
    (: nothing carries the designation :)
    %test:args("test_mdiv_01", "99")  %test:assertEmpty
    function st:test-measure-reference($mdivId as xs:string, $designation as xs:string) as xs:string? {
        source:measure-reference(
            source:resolve-measure-in-mdiv(doc($st:parts-labelled), $mdivId, $designation),
            $designation)
};


(: source:resolve-measure-in-mdiv =========================================== :)

declare
    (: a designation occurring once per part yields one measure per part :)
    %test:args("test_mdiv_01", "1")     %test:assertEquals("2")
    %test:args("test_mdiv_01", "2b")    %test:assertEquals("2")
    (: an mdiv without parts yields a single measure :)
    %test:args("test_mdiv_02", "1")     %test:assertEquals("1")
    (: the lookup is scoped to the mdiv: mdiv 2's designation is not visible in mdiv 1 :)
    %test:args("test_mdiv_01", "99")    %test:assertEquals("0")
    %test:args("no-such-mdiv", "1")     %test:assertEquals("0")
    (: a designation the rest stands for resolves to the measure carrying it, alongside the
       part that writes it out :)
    %test:args("test_mdiv_03", "3")     %test:assertEquals("2")
    (: every number of a range resolves back to the one measure covering it :)
    %test:args("test_mdiv_04", "2")     %test:assertEquals("1")
    (: with both forms present only the expanded measure answers :)
    %test:args("test_mdiv_05", "2")     %test:assertEquals("1")
    (: empty arguments resolve to nothing rather than to every measure :)
    %test:args("", "1")                 %test:assertEquals("0")
    %test:args("test_mdiv_01", "")      %test:assertEquals("0")
    function st:test-resolve-measure-in-mdiv($mdivId as xs:string, $designation as xs:string) as xs:string {
        string(count(source:resolve-measure-in-mdiv(doc($st:parts-labelled), $mdivId, $designation)))
};


(: source:resolve-virtual-measure-id ======================================== :)

declare
    (: one measure per part :)
    %test:args("measure_test_mdiv_01_1")        %test:assertEquals("2")
    %test:args("measure_test_mdiv_01_2b")       %test:assertEquals("2")
    (: an mdiv without parts yields a single measure :)
    %test:args("measure_test_mdiv_02_1")        %test:assertEquals("1")
    (: a real measure @xml:id is not a virtual ID, even though it starts with 'measure_' :)
    %test:args("measure_3f9a1c2d-flauto-one")   %test:assertEquals("0")
    (: a designation that occurs in no measure of that mdiv :)
    %test:args("measure_test_mdiv_01_99")       %test:assertEquals("0")
    (: not a virtual ID at all :)
    %test:args("no-such-id")                    %test:assertEquals("0")
    function st:test-resolve-virtual-measure-id-count($id as xs:string) as xs:string {
        string(count(source:resolve-virtual-measure-id(doc($st:parts-labelled), $id)))
};

declare
    (: resolution is by designation, so the two parts' measures come back in document order :)
    %test:args("measure_test_mdiv_01_2b")
    %test:assertEquals("measure_5b7e4d8a-flauto-two measure_1e4a9b7c-oboe-two")
    function st:test-resolve-virtual-measure-id-members($id as xs:string) as xs:string {
        string-join(
            source:resolve-virtual-measure-id(doc($st:parts-labelled), $id)/string(@xml:id),
            ' ')
};


(: source:resolve-measure-ref =============================================== :)

declare
    (: a real @xml:id wins even though it starts with 'measure_' - without this guard
     : the reference would be parsed as a virtual ID and resolve to nothing :)
    %test:args("measure_3f9a1c2d-flauto-one")   %test:assertEquals("measure_3f9a1c2d-flauto-one")
    (: a virtual ID resolves to every part's measure :)
    %test:args("measure_test_mdiv_01_2b")
    %test:assertEquals("measure_5b7e4d8a-flauto-two measure_1e4a9b7c-oboe-two")
    (: neither kind :)
    %test:args("no-such-id")                    %test:assertEquals("")
    function st:test-resolve-measure-ref($id as xs:string) as xs:string {
        string-join(
            source:resolve-measure-ref(doc($st:parts-labelled), $id)/string(@xml:id),
            ' ')
};


(: round trip ============================================================== :)

declare
    %test:args("measure_3f9a1c2d-flauto-one")   %test:assertTrue
    (: the alphanumeric label is the interesting case: nothing normalises it on either side :)
    %test:args("measure_5b7e4d8a-flauto-two")   %test:assertTrue
    %test:args("measure_7d3b5e0f-score-one")    %test:assertTrue
    function st:test-virtual-measure-id-round-trip($measureId as xs:string) as xs:boolean {
        let $doc := doc($st:parts-labelled)
        let $measure := $doc/id($measureId)
        let $resolved := source:resolve-virtual-measure-id($doc, source:get-virtual-measure-id($measure))
        return
            (: General comparison, not 'eq': source:resolve-virtual-measure-id returns one
               measure per part, and 'eq' rejects a sequence of more than one (err:XPTY0004).
               The round trip is satisfied when the ID resolves back to a set containing the
               measure it was built from. :)
            $measure/@xml:id = $resolved/@xml:id
};
